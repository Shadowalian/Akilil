<?php

namespace Tests\Feature\Api\Professional;

use App\Filament\Resources\ProfessionalProfileResource\Pages\ListProfessionalProfiles;
use App\Models\Category;
use App\Models\ProfessionalProfile;
use App\Models\User;
use App\Notifications\AdminMessageNotification;
use App\Notifications\ApplicationReceivedNotification;
use App\Notifications\ProfessionalVerifiedNotification;
use App\Services\ProfessionalApplication;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Facades\Storage;
use Illuminate\Validation\ValidationException;
use Livewire\Livewire;
use Spatie\Permission\Models\Role;
use Tests\TestCase;

/** A new professional applies with experience and papers; an admin decides. */
class ApplicationTest extends TestCase
{
    use RefreshDatabase;

    private User $pro;
    private User $admin;

    protected function setUp(): void
    {
        parent::setUp();
        Notification::fake();
        Storage::fake(config('filesystems.private_disk', 'local'));
        foreach (['psychiatry', 'cooking'] as $slug) {
            Category::factory()->create(['slug' => $slug]);
        }
        $this->admin = User::factory()->create(['role' => 'admin']);
        $this->admin->assignRole(Role::findOrCreate('admin'));

        $this->postJson('/api/auth/register-professional', [
            'name' => 'Dr. New', 'email' => 'new@example.com', 'password' => 'ProPass-9',
            'password_confirmation' => 'ProPass-9', 'category' => 'psychiatry',
        ])->assertCreated()->assertJsonPath('user.professional_status', 'pending');
        $this->pro = User::where('email', 'new@example.com')->firstOrFail();
        $this->actingAs($this->pro);
    }

    private function send(array $change = [])
    {
        return $this->postJson('/api/professionals/onboarding/submit', $change + [
            'category' => 'psychiatry', 'experience_years' => 6, 'phone' => '+251 911 000 000',
            'experience_summary' => 'Six years at a hospital in Addis Ababa, then my own practice.',
            'bio' => 'I help adults with worry, sleep and grief, one step at a time.',
        ]);
    }

    private function paper(string $type): void
    {
        $this->post('/api/professionals/onboarding/documents', [
            'document_type' => $type, 'file' => UploadedFile::fake()->create("{$type}.jpg", 50, 'image/jpeg'),
        ])->assertCreated();
    }

    private function profile(): ProfessionalProfile
    {
        return $this->pro->professionalProfile()->firstOrFail();
    }

    public function test_an_application_without_experience_or_papers_is_refused(): void
    {
        $this->send(['experience_years' => 0, 'bio' => 'Hi'])->assertJsonValidationErrors(['experience_years', 'bio']);
        $this->send()->assertJsonValidationErrors(['government_id', 'proof']);
        $this->paper('government_id');
        $this->paper('certification');      // not enough for psychiatry
        $this->send()->assertJsonValidationErrors('proof')->assertJsonMissingValidationErrors('government_id');

        $this->assertSame('pending', $this->profile()->verification_status);
        Notification::assertNotSentTo($this->admin, ApplicationReceivedNotification::class);
        $this->expectException(ValidationException::class);
        app(ProfessionalApplication::class)->approve($this->profile(), $this->admin->id);
    }

    public function test_apply_decline_correct_and_approve(): void
    {
        $this->paper('government_id');
        $this->paper('degree');
        $this->send()->assertOk()->assertJsonPath('application.status', 'in_review')->assertJsonPath('application.can_edit', false);
        Notification::assertSentTo($this->admin, ApplicationReceivedNotification::class, function ($n) {
            $mail = $n->toMail($this->admin);

            return ! str_contains(json_encode([$mail->subject, $mail->introLines, $mail->viewData]), 'Dr. New');
        });
        $this->send()->assertStatus(422);

        Livewire::actingAs($this->admin)->test(ListProfessionalProfiles::class)
            ->callTableAction('reject', $this->profile(), ['rejection_reason' => 'The degree is not readable.']);
        Notification::assertSentTo($this->pro, AdminMessageNotification::class);
        $this->actingAs($this->pro->fresh())->getJson('/api/professionals/onboarding/status')->assertOk()
            ->assertJsonPath('application.status', 'rejected')
            ->assertJsonPath('application.review_note', 'The degree is not readable.')
            ->assertJsonPath('application.can_edit', true);

        $this->send()->assertOk();
        Livewire::actingAs($this->admin)->test(ListProfessionalProfiles::class)
            ->callTableAction('approve', $this->profile());
        $this->assertSame('approved', $this->profile()->verification_status);
        $this->assertTrue((bool) $this->profile()->is_accepting_clients);
        Notification::assertSentTo($this->pro, ProfessionalVerifiedNotification::class);
        $this->actingAs($this->pro->fresh())->getJson('/api/me')->assertJsonPath('professional_status', 'approved');
    }

    public function test_nobody_can_open_for_bookings_before_approval(): void
    {
        $this->putJson('/api/me/professional-profile', ['is_accepting_clients' => true, 'bio' => 'Saved'])->assertOk();
        $this->assertFalse((bool) $this->profile()->is_accepting_clients);
        $this->assertSame('Saved', $this->profile()->bio);
    }

    public function test_professionals_approved_before_are_left_alone(): void
    {
        $old = User::factory()->create(['role' => 'professional']);
        ProfessionalProfile::factory()->approved()->create([
            'user_id' => $old->id, 'category_id' => Category::first()->id, 'bio' => null, 'is_accepting_clients' => true,
        ]);
        $this->actingAs($old)->getJson('/api/professionals/onboarding/status')->assertOk()
            ->assertJsonPath('pending_steps', [])->assertJsonPath('application.status', 'approved');
        $this->putJson('/api/me/professional-profile', ['is_accepting_clients' => true])->assertOk();
        $this->assertTrue((bool) $old->professionalProfile->fresh()->is_accepting_clients);
    }
}
