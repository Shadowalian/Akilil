<?php

namespace Tests\Feature\Api;

use App\Models\Appointment;
use App\Models\Category;
use App\Models\ProfessionalProfile;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/** Buttons in the two apps that no other test presses, with exactly what the apps send. */
class EveryButtonTest extends TestCase
{
    use RefreshDatabase;

    private User $client;
    private User $stranger;
    private User $pro;
    private Appointment $appt;

    protected function setUp(): void
    {
        parent::setUp();
        $this->client = User::factory()->create(['role' => 'user', 'date_of_birth' => '1990-01-01']);
        $this->stranger = User::factory()->create(['role' => 'user', 'date_of_birth' => '1990-01-01']);
        $this->pro = User::factory()->create(['role' => 'professional']);
        $profile = ProfessionalProfile::factory()->approved()->create([
            'user_id' => $this->pro->id, 'category_id' => Category::factory()->create()->id,
        ]);
        $this->appt = Appointment::create([
            'user_id' => $this->client->id, 'professional_user_id' => $this->pro->id, 'professional_profile_id' => $profile->id,
            'scheduled_at' => now()->subHour(), 'duration_minutes' => 45, 'session_type' => 'video', 'status' => 'completed',
            'price_cents' => 0, 'currency' => 'ETB', 'user_timezone' => 'UTC', 'professional_timezone' => 'UTC',
        ]);
    }

    private function as(User $user, string $method, string $path, array $data = [])
    {
        $this->app['auth']->forgetGuards();

        return $this->withToken($user->createToken('t')->plainTextToken)->json($method, "/api$path", $data);
    }

    public function test_journal_entry_without_a_mood_can_be_edited(): void
    {
        $id = $this->as($this->client, 'POST', '/journal-entries', ['title' => null, 'content' => 'one', 'mood_score' => null])
            ->assertCreated()->json('id') ?? \App\Models\JournalEntry::value('id');
        $this->as($this->client, 'PUT', "/journal-entries/$id", ['title' => null, 'content' => 'two', 'mood_score' => null])->assertOk();
        $this->as($this->stranger, 'PUT', "/journal-entries/$id", ["content" => "x"])->assertStatus(404);
        $this->as($this->stranger, 'DELETE', "/journal-entries/$id")->assertStatus(404);
        $this->as($this->client, 'DELETE', "/journal-entries/$id")->assertSuccessful();
    }

    public function test_vents(): void
    {
        $this->as($this->client, 'POST', '/vents', ['content_type' => 'text', 'content' => 'argh', 'is_anonymous' => false])->assertSuccessful();
        $id = $this->as($this->client, 'GET', '/vents')->assertOk()->assertJsonPath('data.0.content', 'argh')->json('data.0.id');
        $this->as($this->stranger, 'GET', '/vents')->assertJsonCount(0, 'data');
        $this->assertGreaterThanOrEqual(400, $this->as($this->stranger, 'DELETE', "/vents/$id")->status());
        $this->as($this->client, 'DELETE', "/vents/$id")->assertSuccessful();
        $this->as($this->client, 'GET', '/vents')->assertJsonCount(0, 'data');
    }

    public function test_goals_and_habits(): void
    {
        $this->as($this->client, 'POST', '/goals', ['title' => 'Walk'])->assertCreated();
        $goal = $this->as($this->client, 'GET', '/goals')->assertJsonPath('data.0.progress', 0)->json('data.0.id');
        $this->as($this->client, 'PUT', "/goals/$goal", ['progress' => 25])->assertOk();
        $this->as($this->client, 'GET', '/goals')->assertJsonPath('data.0.progress', 25);
        $this->as($this->stranger, 'DELETE', "/goals/$goal")->assertStatus(404);
        $this->as($this->client, 'DELETE', "/goals/$goal")->assertSuccessful();

        $this->as($this->client, 'POST', '/habits', ['title' => 'Water'])->assertCreated();
        $habit = $this->as($this->client, 'GET', '/habits')->json('data.0.id');
        $this->as($this->client, 'PUT', "/habits/$habit", ['title' => 'Tea'])->assertOk();
        $this->as($this->client, 'GET', '/habits')->assertJsonPath('data.0.title', 'Tea');
        $this->as($this->stranger, 'DELETE', "/habits/$habit")->assertStatus(404);
        $this->as($this->client, 'DELETE', "/habits/$habit")->assertSuccessful();
    }

    public function test_session_notes_are_for_the_professional_only(): void
    {
        $url = "/appointments/{$this->appt->id}/notes";
        $this->as($this->pro, 'POST', $url, ['notes' => 'Better sleep', 'action_items' => null])->assertCreated();
        $this->as($this->pro, 'GET', $url)->assertOk()->assertJsonPath('data.0.notes', 'Better sleep');
        $this->as($this->client, 'GET', $url)->assertStatus(403);
    }

    public function test_notices_and_profile_and_messages(): void
    {
        $this->as($this->client, 'POST', '/notifications/read-all')->assertOk();
        $this->as($this->client, 'GET', '/notifications')->assertOk();
        $this->as($this->pro, 'GET', '/me/professional-profile')->assertOk()->assertJsonStructure(['bio', 'care_formats', 'age_groups', 'hourly_rate_cents']);

        $chat = $this->as($this->client, 'POST', '/conversations', ['participant_user_id' => $this->pro->id])->assertCreated()->json('id');
        $this->as($this->stranger, 'POST', '/conversations', ['participant_user_id' => $this->pro->id])->assertStatus(403);
        $first = $this->as($this->client, 'POST', "/conversations/$chat/messages", ['message_type' => 'text', 'content' => 'hi', 'client_uuid' => (string) \Str::uuid()])->assertCreated()->json('id');
        $this->as($this->client, 'POST', "/conversations/$chat/messages", ['message_type' => 'text', 'content' => 'there'])->assertCreated();

        $this->as($this->pro, 'GET', '/conversations')->assertJsonPath('data.0.unread_count', 2)->assertJsonPath('data.0.last_message.preview', 'there');
        $this->as($this->client, 'GET', '/conversations')->assertJsonPath('data.0.unread_count', 0);
        $this->as($this->pro, 'GET', "/conversations/$chat/messages?after=$first")->assertJsonCount(1, 'data');
        $this->as($this->pro, 'GET', '/conversations')->assertJsonPath('data.0.unread_count', 0);
        $this->as($this->stranger, 'GET', "/conversations/$chat/messages")->assertStatus(403);
        // Older messages, page by page.
        $page = $this->as($this->client, 'GET', "/conversations/$chat/messages?per_page=1")->assertJsonPath('data.0.content_encrypted', 'there');
        $this->as($this->client, 'GET', "/conversations/$chat/messages?per_page=1&cursor=".$page->json('next_cursor'))->assertJsonPath('data.0.content_encrypted', 'hi');
    }

    public function test_family(): void
    {
        $child = ['name' => 'Sara', 'date_of_birth' => now()->subYears(15)->toDateString(), "relationship" => "parent", 'guardian_consent' => true];
        $id = $this->as($this->client, 'POST', '/dependents', $child)->assertCreated()->json('id') ?? \App\Models\Dependent::value('id');
        $this->as($this->stranger, 'DELETE', "/dependents/$id")->assertStatus(404);
        $this->as($this->client, 'DELETE', "/dependents/$id")->assertSuccessful();
        $this->as($this->client, 'GET', '/dependents')->assertJsonCount(0, 'data');
    }

    public function test_groups_can_be_left_and_archived(): void
    {
        $id = $this->as($this->pro, 'POST', '/therapy-groups', ['title' => 'Calm', 'is_open' => true])->assertCreated()->json('id') ?? \App\Models\TherapyGroup::value('id');
        $this->as($this->client, 'POST', "/therapy-groups/$id/join")->assertSuccessful();
        $this->as($this->client, 'POST', "/therapy-groups/$id/leave")->assertSuccessful();
        $this->as($this->client, 'POST', "/therapy-groups/$id/archive")->assertStatus(403);
        $this->as($this->pro, 'POST', "/therapy-groups/$id/archive")->assertSuccessful();
    }

    public function test_time_off_can_be_removed_and_two_weeks_come_in_one_answer(): void
    {
        $this->as($this->pro, 'PUT', '/professional/availability/schedule', []);
        foreach (range(1, 7) as $day) {
            $this->pro->availabilitySlotRules()->create(['weekday' => $day, 'start_time' => '09:00', 'end_time' => '12:00',
                'slot_duration_minutes' => 45, 'timezone' => 'UTC', 'is_active' => true]);
        }
        $off = $this->as($this->pro, 'POST', '/professional/availability/blocks', [
            'start_at' => now()->addDays(2)->startOfDay()->toIso8601String(), 'end_at' => now()->addDays(2)->endOfDay()->toIso8601String(),
        ])->assertCreated();
        $profile = $this->appt->professional_profile_id;
        $url = "/professionals/$profile/available-slots?date=".now()->toDateString().'&timezone=UTC&days=5';

        $days = collect($this->as($this->client, 'GET', $url)->assertOk()->json('days'))->keyBy('date');
        $this->assertCount(5, $days);
        $this->assertSame([], $days[now()->addDays(2)->toDateString()]['slots']);
        $this->assertNotEmpty($days[now()->addDay()->toDateString()]['slots']);
        // Each day is exactly what asking for that day alone gives.
        $one = $this->as($this->client, 'GET', "/professionals/$profile/available-slots?date=".now()->addDay()->toDateString().'&timezone=UTC')->json('slots');
        $this->assertSame($one, $days[now()->addDay()->toDateString()]['slots']);

        $id = $off->json('id') ?? $off->json('data.id');
        $this->as($this->client, 'DELETE', "/professional/availability/blocks/$id")->assertStatus(403);
        $this->as($this->pro, 'DELETE', "/professional/availability/blocks/$id")->assertSuccessful();
        $days = collect($this->as($this->client, 'GET', $url)->json('days'))->keyBy('date');
        $this->assertNotEmpty($days[now()->addDays(2)->toDateString()]['slots']);
    }
}
