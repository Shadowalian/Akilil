<?php

namespace Tests\Feature\Push;

use App\Jobs\SendAppointmentReminderJob;
use App\Models\Appointment;
use App\Models\Conversation;
use App\Models\ConversationParticipant;
use App\Models\Device;
use App\Models\User;
use App\Notifications\AdminMessageNotification;
use App\Notifications\AppointmentReminderNotification;
use App\Notifications\BookingConfirmedNotification;
use App\Notifications\Channels\PushChannel;
use App\Notifications\NewMessageNotification;
use App\Services\Push\PushFailed;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Facades\Queue;
use Tests\TestCase;

class PushDeliveryTest extends TestCase
{
    use RefreshDatabase;

    private string $keyFile;

    protected function setUp(): void
    {
        parent::setUp();
        $this->keyFile = tempnam(sys_get_temp_dir(), 'fcm');
        file_put_contents($this->keyFile, json_encode([
            'project_id' => 'akilil-test',
            'client_email' => 'push@akilil-test.iam.gserviceaccount.com',
            'private_key' => file_get_contents(base_path('tests/Fixtures/fcm-test-key.pem')),
        ]));
        config(['services.fcm.service_account' => $this->keyFile]);
    }

    protected function tearDown(): void
    {
        @unlink($this->keyFile);
        parent::tearDown();
    }

    private function phone(User $user, string $token, string $locale = 'en'): Device
    {
        return Device::create(['user_id' => $user->id, 'platform' => 'android', 'push_token' => $token, 'locale' => $locale, 'is_active' => true]);
    }

    private function google(array $answers): void
    {
        Http::fake([
            'oauth2.googleapis.com/*' => Http::response(['access_token' => 'tok', 'expires_in' => 3600]),
            'fcm.googleapis.com/*' => function ($request) use ($answers) {
                return $answers[$request->data()['message']['token']] ?? Http::response(['name' => 'ok']);
            },
        ]);
    }

    private function unregistered()
    {
        return Http::response(['error' => ['status' => 'NOT_FOUND', 'details' => [['errorCode' => 'UNREGISTERED']]]], 404);
    }

    public function test_a_push_reaches_the_phone_in_its_own_language(): void
    {
        $this->google([]);
        $user = User::factory()->create();
        $this->phone($user, 'phone-en');
        $this->phone($user, 'phone-am', 'am');

        app(PushChannel::class)->send($user, new AdminMessageNotification('Subject', 'Secret body'));

        Http::assertSent(fn ($r) => str_contains($r->url(), '/projects/akilil-test/messages:send')
            && $r->hasHeader('Authorization', 'Bearer tok')
            && $r['message']['token'] === 'phone-en'
            && $r['message']['notification']['title'] === 'Message from Akilil'
            && $r['message']['data']['type'] === 'admin_message');
        Http::assertSent(fn ($r) => ($r->data()['message']['token'] ?? '') === 'phone-am'
            && $r['message']['notification']['title'] === __('Message from Akilil', locale: 'am'));
        // Nothing private on the lock screen.
        Http::assertNotSent(fn ($r) => str_contains($r->body(), 'Secret body'));
        $this->assertSame('en', app()->getLocale());
    }

    public function test_a_dead_token_is_dropped_and_the_other_phone_still_gets_it(): void
    {
        $this->google(['dead' => $this->unregistered()]);
        $user = User::factory()->create();
        $dead = $this->phone($user, 'dead');
        $live = $this->phone($user, 'live');

        app(PushChannel::class)->send($user, new AdminMessageNotification('s', 'b'));

        $this->assertFalse($dead->fresh()->is_active);
        $this->assertTrue($live->fresh()->is_active);
    }

    public function test_an_outage_is_retried_and_does_not_drop_the_phone(): void
    {
        $this->google(['live' => Http::response(['error' => ['status' => 'UNAVAILABLE']], 503)]);
        $user = User::factory()->create();
        $phone = $this->phone($user, 'live');

        try {
            app(PushChannel::class)->send($user, new AdminMessageNotification('s', 'b'));
            $this->fail('Expected a retry.');
        } catch (PushFailed) {
        }
        $this->assertTrue($phone->fresh()->is_active);
    }

    public function test_without_firebase_nothing_is_sent_and_nothing_breaks(): void
    {
        config(['services.fcm.service_account' => '']);
        Http::fake();
        $user = User::factory()->create();
        $this->phone($user, 'x');

        app(PushChannel::class)->send($user, new AdminMessageNotification('s', 'b'));

        Http::assertNothingSent();
    }

    public function test_a_shared_phone_belongs_to_whoever_signed_in_last(): void
    {
        $first = User::factory()->create();
        $second = User::factory()->create();
        $this->phone($first, 'same-phone-token');

        $this->actingAs($second, 'sanctum')
            ->postJson('/api/device-tokens', ['platform' => 'android', 'push_token' => 'same-phone-token', 'locale' => 'am'])
            ->assertCreated();

        $this->assertSame([$second->id], Device::where('push_token', 'same-phone-token')->pluck('user_id')->all());
    }

    public function test_signing_out_stops_notifications_on_that_phone_only(): void
    {
        $user = User::factory()->create();
        $this->phone($user, 'this-phone');
        $this->phone($user, 'other-phone');

        $this->withToken($user->createToken('t')->plainTextToken)
            ->postJson('/api/auth/logout', ['push_token' => 'this-phone'])->assertOk();

        $this->assertSame(['other-phone'], $user->devices()->pluck('push_token')->all());
    }

    public function test_every_notification_is_queued_so_a_mail_outage_cannot_break_a_request(): void
    {
        foreach (glob(app_path('Notifications/*.php')) as $file) {
            $class = 'App\\Notifications\\'.basename($file, '.php');
            $this->assertTrue(is_subclass_of($class, ShouldQueue::class), "{$class} must be queued");
        }
    }

    public function test_a_message_notifies_the_other_person_without_copying_its_text(): void
    {
        $this->google([]);
        [$a, $b] = [User::factory()->create(), User::factory()->create()];
        $this->phone($b, 'b-phone');
        $conv = Conversation::create(['type' => 'direct', 'created_by' => $a->id]);
        foreach ([$a, $b] as $u) {
            ConversationParticipant::create(['conversation_id' => $conv->id, 'user_id' => $u->id, 'joined_at' => now()]);
        }

        foreach (['I feel very low', 'are you there'] as $text) {
            $this->actingAs($a, 'sanctum')->postJson("/api/conversations/{$conv->id}/messages", ['message_type' => 'text', 'content' => $text])->assertCreated();
        }

        // Two messages, one unread notice, and none for the sender.
        $notices = $b->notifications()->where('type', NewMessageNotification::class)->get();
        $this->assertCount(1, $notices);
        $this->assertSame(0, $a->notifications()->count());
        $this->assertStringNotContainsString('low', json_encode($notices->first()->data));
        Http::assertSent(fn ($r) => ($r->data()['message']['data']['conversation_id'] ?? null) === (string) $conv->id);
        Http::assertNotSent(fn ($r) => str_contains($r->body(), 'very low'));
    }

    private function appointment(\DateTimeInterface $at): Appointment
    {
        $client = User::factory()->create(['name' => 'Hana']);
        $pro = User::factory()->create(['name' => 'Dr Bekele', 'role' => 'professional']);

        return Appointment::create([
            'user_id' => $client->id, 'professional_user_id' => $pro->id,
            'professional_profile_id' => \App\Models\ProfessionalProfile::create([
                'user_id' => $pro->id,
                'category_id' => \App\Models\Category::create(['slug' => 'c', 'name' => 'C', 'is_active' => true])->id,
            ])->id,
            'scheduled_at' => $at, 'duration_minutes' => 45, 'status' => 'confirmed', 'session_type' => 'video',
            'user_timezone' => '+03:00', 'professional_timezone' => 'UTC', 'price_cents' => 0, 'currency' => 'ETB',
        ]);
    }

    public function test_reminders_are_skipped_when_they_would_no_longer_be_true(): void
    {
        Notification::fake();
        $this->travelTo('2027-01-05 09:00:00');
        $appt = $this->appointment(now()->addDay());

        // Moved two days later: the job queued for the old time says nothing.
        $appt->update(['scheduled_at' => now()->addDays(3)]);
        (new SendAppointmentReminderJob($appt->id, 'reminder_24h'))->handle();
        Notification::assertNothingSent();

        $this->travelTo('2027-01-07 09:00:00');
        (new SendAppointmentReminderJob($appt->id, 'reminder_24h'))->handle();
        (new SendAppointmentReminderJob($appt->id, 'reminder_24h'))->handle();   // duplicate job
        Notification::assertSentTimes(AppointmentReminderNotification::class, 2);   // client + professional, once each
    }

    public function test_the_professional_is_told_who_wants_to_book_and_when(): void
    {
        $this->travelTo('2027-01-05 09:00:00');
        $appt = $this->appointment(now()->addDay());
        $pro = $appt->professional;
        $push = (new \App\Notifications\BookingRequestedNotification($appt))->toPush($pro);
        $this->assertSame('Hana wants to book with you', $push['title']);
        $this->assertSame('Wed 6 Jan, 12:00 PM. Open Akilil to accept or decline.', $push['body']);
        $this->assertSame('Hana booked a session with you', (new BookingConfirmedNotification($appt))->toPush($pro)['title']);
        $this->assertStringNotContainsString('Hana', json_encode((new BookingConfirmedNotification($appt))->toPush($appt->client)));

        app()->setLocale('am');
        $this->assertStringContainsString('Hana ከእርስዎ', (new \App\Notifications\BookingRequestedNotification($appt))->toPush($pro)['title']);
    }

    public function test_a_talk_now_request_reaches_the_professional(): void
    {
        Notification::fake();
        $appt = $this->appointment(now()->addDay());
        $pro = $appt->professional;
        $pro->professionalProfile->update(['verification_status' => 'approved', 'is_accepting_clients' => true]);
        $path = collect(\Illuminate\Support\Facades\Route::getRoutes())
            ->first(fn ($r) => str_contains($r->getActionName(), 'ListeningRequestController') && in_array('POST', $r->methods()))->uri();
        $this->actingAs($appt->client)->postJson("/{$path}", ['professional_user_id' => $pro->id])->assertCreated();
        Notification::assertSentTo($pro, \App\Notifications\BookingRequestedNotification::class,
            fn ($n) => $n->toPush($pro)['title'] === 'Hana wants to talk now');
    }

    public function test_only_future_reminders_are_queued(): void
    {
        Queue::fake();
        $this->travelTo('2027-01-05 09:00:00');
        SendAppointmentReminderJob::schedule($this->appointment(now()->addHours(5)));
        Queue::assertPushed(SendAppointmentReminderJob::class, 3);
        foreach (['reminder_1h', 'reminder_10m', 'session_started'] as $kind) {
            Queue::assertPushed(fn (SendAppointmentReminderJob $j) => $j->kind === $kind);
        }
    }

    public function test_both_sides_are_called_to_the_room_at_the_time(): void
    {
        Notification::fake();
        $this->travelTo('2027-01-05 09:00:00');
        $appt = $this->appointment(now()->addMinutes(10));
        $partner = User::factory()->create();
        $appt->participants()->create(['user_id' => $partner->id, 'name' => 'P', 'role' => 'partner', 'invite_token' => 't1', 'status' => 'accepted']);
        $appt->participants()->create(['user_id' => User::factory()->create()->id, 'name' => 'Q', 'role' => 'partner', 'invite_token' => 't2', 'status' => 'declined']);

        (new SendAppointmentReminderJob($appt->id, 'reminder_10m'))->handle();
        Notification::assertSentTimes(AppointmentReminderNotification::class, 3);

        // The professional is in the room already; the others are still told.
        $appt->update(['status' => 'in_progress']);
        $this->travelTo('2027-01-05 09:10:02');
        (new SendAppointmentReminderJob($appt->id, 'session_started'))->handle();
        Notification::assertSentTimes(AppointmentReminderNotification::class, 6);
        Notification::assertSentTo($appt->client, AppointmentReminderNotification::class,
            fn ($n, $channels) => $n->kind === 'session_started' && ! in_array('mail', $channels, true));

        // A worker that was down for an hour says nothing.
        $this->travelTo('2027-01-05 10:30:00');
        \Illuminate\Support\Facades\Cache::flush();
        (new SendAppointmentReminderJob($appt->id, 'session_started'))->handle();
        Notification::assertSentTimes(AppointmentReminderNotification::class, 6);
    }

    public function test_emails_name_the_other_person_and_use_the_readers_clock(): void
    {
        $this->travelTo('2027-01-05 09:00:00');
        $appt = $this->appointment(now()->addDay());   // 09:00 UTC = 12:00 in Addis Ababa

        $toClient = (string) (new AppointmentReminderNotification($appt, 'reminder_24h'))->toMail($appt->client)->render();
        $toPro = (string) (new AppointmentReminderNotification($appt, 'reminder_24h'))->toMail($appt->professional)->render();

        $this->assertStringContainsString('with Dr Bekele', $toClient);
        $this->assertMatchesRegularExpression('/Wednesday 6 January 2027.*12:00 PM.*GMT\+03:00/s', $toClient);
        $this->assertStringContainsString('with Hana', $toPro);
        $this->assertMatchesRegularExpression('/12:00 PM.*GMT\+03:00/s', $toPro);   // zone unknown: Ethiopia

        $booked = (string) (new BookingConfirmedNotification($appt))->toMail($appt->professional)->render();
        $this->assertStringContainsString('Hana booked a session with you', $booked);
    }
}
