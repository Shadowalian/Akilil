<?php

namespace Tests\Support;

use App\Models;
use App\Models\User;
use App\Services\TwoFactorService;
use Spatie\Permission\Models\Role;

/** One of everything the admin panel shows, so every page renders a real row. */
trait SeedsAdminWorld
{
    protected function staff(string $role): User
    {
        foreach (['admin', 'support', 'moderator'] as $r) {
            Role::firstOrCreate(['name' => $r, 'guard_name' => 'web']);
        }
        $user = User::factory()->create([
            'totp_secret'       => app(TwoFactorService::class)->generateSecret(),
            'totp_enabled'      => true,
            'totp_confirmed_at' => now(),
        ]);
        $user->assignRole($role);

        return $user;
    }

    protected function seedWorld(): array
    {
        $client = User::factory()->create(['role' => 'user', 'phone' => '+251911000000', 'date_of_birth' => '1990-01-01']);
        $proUser = User::factory()->create(['role' => 'professional']);
        $category = Models\Category::create(['name' => 'Psychiatry', 'slug' => 'psychiatry', 'is_active' => true]);
        $profile = Models\ProfessionalProfile::create([
            'user_id' => $proUser->id, 'category_id' => $category->id, 'verification_status' => 'pending',
            'hourly_rate_cents' => 50000, 'currency' => 'ETB', 'session_duration_minutes' => 50,
            'is_accepting_clients' => true, 'bio' => 'Bio',
        ]);
        $wallet = Models\Wallet::create(['user_id' => $client->id, 'currency' => 'ETB', 'balance_cents' => 100000]);
        $appt = Models\Appointment::create([
            'user_id' => $client->id, 'professional_user_id' => $proUser->id, 'professional_profile_id' => $profile->id,
            'scheduled_at' => now()->addDays(3), 'user_timezone' => 'Africa/Addis_Ababa', 'professional_timezone' => 'Africa/Addis_Ababa',
            'duration_minutes' => 50, 'session_type' => 'video', 'status' => 'confirmed',
            'price_cents' => 50000, 'currency' => 'ETB', 'care_format' => 'individual',
        ]);
        $payment = Models\Transaction::create([
            'wallet_id' => $wallet->id, 'user_id' => $client->id, 'type' => 'payment', 'status' => 'succeeded',
            'amount_cents' => 50000, 'currency' => 'ETB', 'processed_at' => now(),
            'reference_type' => Models\Appointment::class, 'reference_id' => $appt->id,
        ]);
        Models\CallSession::create(['appointment_id' => $appt->id, 'provider' => 'jitsi', 'room_name' => 'r1', 'status' => 'completed', 'started_at' => now()->subHour(), 'ended_at' => now()]);
        Models\SessionNote::create(['appointment_id' => $appt->id, 'professional_user_id' => $proUser->id, 'client_user_id' => $client->id, 'notes' => 'Private']);
        Models\SafetyPlan::create(['user_id' => $client->id, 'plan' => ['warning_signs' => ['x']]]);
        Models\CrisisFlag::create([
            'user_id' => $client->id, 'source_type' => 'manual', 'source_id' => 0, 'severity' => 0.9,
            'status' => 'open', 'kind' => 'alert', 'contact_method' => 'phone',
        ]);
        $payout = Models\Payout::create([
            'professional_user_id' => $proUser->id, 'amount_cents' => 10000, 'currency' => 'ETB',
            'status' => 'scheduled', 'scheduled_for' => now()->toDateString(),
        ]);
        Models\Earning::create([
            'professional_user_id' => $proUser->id, 'kind' => 'session', 'source_type' => $appt->getMorphClass(), 'source_id' => $appt->id,
            'gross_cents' => 50000, 'fee_cents' => 10000, 'net_cents' => 40000, 'currency' => 'ETB', 'status' => 'available',
        ]);
        $stream = Models\LiveStream::create([
            'professional_user_id' => $proUser->id, 'category_id' => $category->id, 'title' => 'Live', 'status' => 'live',
            'scheduled_at' => now(), 'started_at' => now(),
        ]);
        Models\Gift::create(['slug' => 'rose', 'name' => 'Rose', 'emoji' => '🌹', 'price_cents' => 1000, 'is_active' => true]);
        $channel = Models\CommunityChannel::create(['created_by' => $client->id, 'slug' => 'general', 'name' => 'General', 'channel_type' => 'support_circle']);
        $post = Models\CommunityPost::create(['channel_id' => $channel->id, 'author_id' => $client->id, 'content' => 'Hello', 'moderation_status' => 'visible']);
        Models\CommunityReport::create(['reporter_id' => $proUser->id, 'subject_type' => Models\CommunityPost::class, 'subject_id' => $post->id, 'reason' => 'spam', 'status' => 'pending']);
        Models\RatingReview::create(['appointment_id' => $appt->id, 'client_user_id' => $client->id, 'professional_user_id' => $proUser->id, 'rating' => 5, 'comment' => 'Great', 'status' => 'visible']);
        $recipe = Models\Recipe::create(['professional_user_id' => $proUser->id, 'title' => 'Shiro', 'status' => 'published', 'published_at' => now()]);
        $group = Models\TherapyGroup::create(['professional_user_id' => $proUser->id, 'category_id' => $category->id, 'title' => 'Grief circle', 'max_members' => 10, 'price_cents' => 20000, 'currency' => 'ETB', 'status' => 'active']);
        $meeting = Models\TherapyGroupMeeting::create(['therapy_group_id' => $group->id, 'title' => 'Week 1', 'scheduled_at' => now()->addDays(2), 'duration_minutes' => 60, 'status' => 'scheduled', 'price_cents' => 20000, 'currency' => 'ETB']);
        Models\TherapyGroupMeetingSeat::create(['therapy_group_meeting_id' => $meeting->id, 'user_id' => $client->id, 'status' => 'reserved', 'price_cents' => 20000, 'currency' => 'ETB']);
        Models\SubscriptionPlan::create(['slug' => 'plus', 'name' => 'Plus', 'price_cents' => 99000, 'currency' => 'ETB', 'interval' => 'monthly']);
        Models\Specialty::create(['category_id' => $category->id, 'slug' => 'anxiety', 'name' => 'Anxiety', 'is_active' => true]);
        Models\Language::create(['code' => 'am', 'name' => 'Amharic', 'is_active' => true]);
        Models\Dependent::create([
            'guardian_user_id' => $client->id, 'name' => 'Abel', 'date_of_birth' => now()->subYears(9)->toDateString(),
            'relationship' => 'child', 'consent_version' => '2026-11', 'consent_accepted_at' => now(),
        ]);
        Models\ProfessionalDocument::create([
            'user_id' => $proUser->id, 'document_type' => 'professional_license', 'file_path' => 'docs/x.pdf',
            'original_filename' => 'license.pdf', 'size_bytes' => 1000, 'mime_type' => 'application/pdf', 'review_status' => 'pending',
        ]);

        return compact('client', 'proUser', 'profile', 'appt', 'payment', 'payout', 'stream', 'post', 'recipe', 'group', 'meeting', 'wallet');
    }
}
