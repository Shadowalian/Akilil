<?php

namespace Tests\Feature\Api\Appointment;

use App\Jobs\SendAppointmentReminderJob;
use App\Models\Appointment;
use App\Models\Category;
use App\Models\ProfessionalProfile;
use App\Models\SessionNote;
use App\Models\User;
use App\Models\Wallet;
use App\Notifications\BookingCancelledNotification;
use App\Notifications\BookingConfirmedNotification;
use App\Notifications\BookingRequestedNotification;
use Carbon\CarbonImmutable;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Facades\Queue;
use Tests\TestCase;

/** Free sessions need the professional's yes. Paid ones are theirs once paid. */
class FreeBookingApprovalTest extends TestCase
{
    use RefreshDatabase;

    private User $client;
    private User $pro;
    private ProfessionalProfile $profile;
    private CarbonImmutable $slot;

    protected function setUp(): void
    {
        parent::setUp();
        Notification::fake();
        Queue::fake();
        $this->client = User::factory()->create(['role' => 'user']);
        $this->pro = User::factory()->create(['role' => 'professional']);
        $this->profile = ProfessionalProfile::factory()->approved()->create([
            'user_id' => $this->pro->id,
            'category_id' => Category::factory()->create()->id,
            'is_accepting_clients' => true,
            'hourly_rate_cents' => 0,
            'session_duration_minutes' => 45,
        ]);
        $this->pro->availabilitySlotRules()->create([
            'weekday' => 1, 'start_time' => '09:00:00', 'end_time' => '12:00:00',
            'slot_duration_minutes' => 45, 'buffer_minutes' => 0, 'timezone' => 'UTC', 'is_active' => true,
        ]);
        Wallet::create(['user_id' => $this->client->id, 'currency' => $this->profile->currency, 'balance_cents' => 20_000]);
        // A week further on, so it is always more than 24 hours away.
        $this->slot = CarbonImmutable::now('UTC')->next(CarbonImmutable::MONDAY)->addWeek()->setTime(9, 0);
    }

    private function book(?CarbonImmutable $at = null)
    {
        return $this->actingAs($this->client)->postJson('/api/appointments', [
            'professional_user_id' => $this->pro->id,
            'scheduled_at' => ($at ?? $this->slot)->toIso8601String(),
            'duration_minutes' => 45,
        ]);
    }

    private function balance(): int
    {
        return (int) Wallet::where('user_id', $this->client->id)->value('balance_cents');
    }

    public function test_a_free_booking_waits_for_the_professional(): void
    {
        $res = $this->book()->assertCreated()
            ->assertJsonPath('status', 'pending')
            ->assertJsonPath('awaiting_professional', true)
            ->assertJsonPath('join_state', 'closed')
            ->assertJsonPath('confirmed_at', null);

        Notification::assertSentTo($this->pro, BookingRequestedNotification::class);
        Notification::assertNotSentTo($this->client, BookingConfirmedNotification::class);
        Queue::assertNotPushed(SendAppointmentReminderJob::class);

        // The time is held, and nobody can walk in before the answer.
        $this->book()->assertStatus(422);
        $this->travelTo($this->slot);
        foreach ([$this->client, $this->pro] as $user) {
            $this->actingAs($user)->postJson("/api/appointments/{$res->json('id')}/session/start")->assertStatus(422);
        }
    }

    public function test_accepting_confirms_at_the_booked_time(): void
    {
        $id = $this->book()->json('id');

        $this->actingAs($this->client)->postJson("/api/appointments/{$id}/accept")->assertForbidden();
        $this->actingAs($this->pro)->postJson("/api/appointments/{$id}/accept")->assertOk()
            ->assertJsonPath('appointment.status', 'confirmed')
            ->assertJsonPath('appointment.awaiting_professional', false)
            ->assertJsonPath('appointment.join_state', 'early');

        $this->assertTrue(Appointment::find($id)->scheduled_at->equalTo($this->slot));
        Notification::assertSentTo($this->client, BookingConfirmedNotification::class);
        Queue::assertPushed(SendAppointmentReminderJob::class);
        $this->postJson("/api/appointments/{$id}/decline")->assertStatus(422);
    }

    public function test_declining_frees_the_time_and_tells_the_client(): void
    {
        $id = $this->book()->json('id');

        $this->actingAs($this->pro)->postJson("/api/appointments/{$id}/decline")->assertOk()
            ->assertJsonPath('appointment.status', 'cancelled')
            ->assertJsonPath('appointment.cancelled_by_professional', true);

        Notification::assertSentTo($this->client, BookingCancelledNotification::class, fn ($n) => $n->declined);
        $this->postJson("/api/appointments/{$id}/accept")->assertStatus(422);
        $this->book()->assertCreated();
    }

    public function test_a_request_cannot_be_accepted_after_its_time(): void
    {
        $id = $this->book()->json('id');
        $this->travelTo($this->slot->addHour());

        $this->actingAs($this->pro)->postJson("/api/appointments/{$id}/accept")->assertStatus(422);
    }

    public function test_moving_a_free_session_needs_a_new_yes(): void
    {
        $id = $this->book()->json('id');
        $this->actingAs($this->pro)->postJson("/api/appointments/{$id}/accept")->assertOk();

        $this->actingAs($this->client)->putJson("/api/appointments/{$id}/reschedule", [
            'scheduled_at' => $this->slot->addMinutes(90)->toIso8601String(), 'user_timezone' => 'UTC',
        ])->assertOk()->assertJsonPath('status', 'pending');
        Notification::assertSentToTimes($this->pro, BookingRequestedNotification::class, 2);
    }

    public function test_a_paid_booking_cannot_be_declined_only_refunded(): void
    {
        $this->profile->update(['hourly_rate_cents' => 5000]);
        $price = $this->profile->fresh()->priceFor('individual');
        $this->assertGreaterThan(0, $price);

        $id = $this->book()->assertCreated()
            ->assertJsonPath('status', 'confirmed')
            ->assertJsonPath('awaiting_professional', false)
            ->json('id');
        $this->assertSame(20_000 - $price, $this->balance());
        Notification::assertNotSentTo($this->pro, BookingRequestedNotification::class);

        $this->actingAs($this->pro)->postJson("/api/appointments/{$id}/decline")->assertStatus(422);
        $this->assertSame('confirmed', Appointment::find($id)->status);

        // Even at the last minute, the professional's cancellation refunds everything.
        $this->travelTo($this->slot->subMinutes(30));
        $this->actingAs($this->pro)->putJson("/api/appointments/{$id}/cancel")->assertOk()
            ->assertJsonPath('refund_policy', 'full_refund')
            ->assertJsonPath('refunded_cents', $price);
        $this->assertSame(20_000, $this->balance());
        $this->assertDatabaseCount('earnings', 0);
        Notification::assertSentTo($this->client, BookingCancelledNotification::class,
            fn ($n) => ! $n->declined && $n->toArray($this->client)['refunded_cents'] === $price);

        $this->putJson("/api/appointments/{$id}/cancel")->assertStatus(422);
        $this->assertSame(20_000, $this->balance());
    }

    public function test_clearing_sessions_refunds_and_keeps_notes(): void
    {
        $this->profile->update(['hourly_rate_cents' => 5000]);
        $this->book()->assertCreated();
        $done = Appointment::factory()->create([
            'user_id' => $this->client->id, 'professional_user_id' => $this->pro->id,
            'professional_profile_id' => $this->profile->id, 'scheduled_at' => now()->subDay(),
            'status' => 'completed', 'price_cents' => 5000,
        ]);
        SessionNote::create([
            'appointment_id' => $done->id, 'professional_user_id' => $this->pro->id,
            'client_user_id' => $this->client->id, 'notes' => 'x',
        ]);

        // Has a price, but nobody was ever charged: no money may appear.
        Appointment::factory()->create([
            'user_id' => $this->client->id, 'professional_user_id' => $this->pro->id,
            'professional_profile_id' => $this->profile->id, 'scheduled_at' => now()->subWeek(),
            'status' => 'confirmed', 'price_cents' => 7000,
        ]);

        $this->artisan('akilil:clear-sessions --force')->assertSuccessful();

        $this->assertSame(0, Appointment::count());
        $this->assertSame(20_000, $this->balance());     // the unfinished one only
        $this->assertDatabaseCount('session_notes', 1);
        $this->actingAs($this->client)->getJson('/api/appointments')->assertOk()->assertJsonCount(0, 'data');
        $this->actingAs($this->pro)->getJson('/api/professional/appointments')->assertOk()->assertJsonCount(0, 'data');
        $this->artisan('akilil:clear-sessions --force')->assertSuccessful();
    }
}
