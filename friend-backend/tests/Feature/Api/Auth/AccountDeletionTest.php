<?php

namespace Tests\Feature\Api\Auth;

use App\Models\JournalEntry;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class AccountDeletionTest extends TestCase
{
    use RefreshDatabase, \Tests\Support\SeedsAdminWorld;

    public function test_person_can_delete_their_account_and_journal(): void
    {
        $user = User::factory()->create([
            'email' => 'keep@example.com',
            'password' => Hash::make('Pass-word-9'),
            'phone' => '0911000000',
        ]);
        JournalEntry::create(['user_id' => $user->id, 'content' => 'private note']);
        $token = $user->createToken('test')->plainTextToken;

        $this->withToken($token)->deleteJson('/api/me', ['password' => 'Pass-word-9'])
            ->assertOk();

        $this->assertDatabaseMissing('journal_entries', ['user_id' => $user->id]);
        $deleted = User::withTrashed()->find($user->id);
        $this->assertNotNull($deleted->account_deleted_at);
        $this->assertNotNull($deleted->deleted_at);
        $this->assertNotSame('keep@example.com', $deleted->email);
        $this->assertNull($deleted->phone);

        $this->postJson('/api/auth/login', [
            'email' => 'keep@example.com',
            'password' => 'Pass-word-9',
        ])->assertJsonValidationErrors('email');
    }

    public function test_wrong_password_does_not_delete_the_account(): void
    {
        $user = User::factory()->create(['password' => Hash::make('Pass-word-9')]);
        $token = $user->createToken('test')->plainTextToken;

        $this->withToken($token)->deleteJson('/api/me', ['password' => 'nope'])
            ->assertJsonValidationErrors('password');

        $this->assertNull($user->fresh()->deleted_at);
    }

    public function test_website_can_delete_an_account(): void
    {
        $user = User::factory()->create([
            'email' => 'web@example.com',
            'password' => Hash::make('Pass-word-9'),
        ]);

        $this->get('/delete-account')->assertOk()->assertSee('Delete your account');

        $this->post('/delete-account', [
            'email' => 'web@example.com',
            'password' => 'Pass-word-9',
            'confirm' => '1',
        ])->assertRedirect('/delete-account');

        $this->assertNotNull(User::withTrashed()->find($user->id)->account_deleted_at);
    }

    public function test_when_a_professional_leaves_their_clients_are_refunded_and_told(): void
    {
        config(['akilil.currency' => 'ETB']);
        $w = $this->seedWorld();
        [$client, $pro] = [$w['appt']->client, $w['appt']->professional];
        $pro->update(['password' => 'Pass-word-9']);
        $balance = \App\Models\Wallet::where('user_id', $client->id)->value('balance_cents');

        // A withdrawal on its way, then earnings, must be settled first.
        $delete = fn () => $this->actingAs($pro->fresh())->deleteJson('/api/me', ['password' => 'Pass-word-9']);
        $delete()->assertJsonValidationErrors(['password' => 'withdrawal']);
        \App\Models\Payout::query()->update(['status' => 'succeeded', 'amount_cents' => 10000]);
        $delete()->assertJsonValidationErrors(['password' => '300.00 ETB']);
        \App\Models\Payout::query()->update(['amount_cents' => 40000]);
        $seats = (int) \App\Models\TherapyGroupMeetingSeat::where('user_id', $client->id)->where('status', 'reserved')
            ->whereHas('meeting', fn ($q) => $q->where('status', 'scheduled'))->sum('price_cents');
        $this->assertGreaterThan(0, $seats);

        \Illuminate\Support\Facades\Notification::fake();
        $delete()->assertOk();
        $appt = $w['appt']->fresh();
        $this->assertSame(['cancelled', 50000], [$appt->status, $appt->refunded_cents]);
        $this->assertSame($balance + 50000 + $seats, (int) \App\Models\Wallet::where('user_id', $client->id)->value('balance_cents'));
        \Illuminate\Support\Facades\Notification::assertSentTo($client, \App\Notifications\AdminMessageNotification::class);
        \Illuminate\Support\Facades\Notification::assertNotSentTo($pro, \App\Notifications\AdminMessageNotification::class);
    }

    public function test_a_client_does_not_lose_money_by_deleting(): void
    {
        config(['akilil.currency' => 'ETB']);
        $w = $this->seedWorld();
        $client = $w['appt']->client;
        $client->update(['password' => 'Pass-word-9']);
        $delete = fn () => $this->actingAs($client->fresh())->deleteJson('/api/me', ['password' => 'Pass-word-9']);

        $delete()->assertJsonValidationErrors(['password' => 'paid session']);
        $w['appt']->update(['price_cents' => 0]);
        $delete()->assertJsonValidationErrors(['password' => 'paid session']);   // the group seat
        \App\Models\TherapyGroupMeetingSeat::query()->update(['price_cents' => 0]);
        $delete()->assertJsonValidationErrors(['password' => 'wallet']);
        $this->assertNull($client->fresh()->deleted_at);
        \App\Models\Wallet::where('user_id', $client->id)->update(['balance_cents' => 0]);
        $delete()->assertOk();
        $this->assertSame('cancelled', $w['appt']->fresh()->status);
    }
}
