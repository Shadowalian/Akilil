<?php

namespace App\Services;

use App\Models\Appointment;
use App\Models\Payout;
use App\Models\TherapyGroup;
use App\Models\TherapyGroupMeeting;
use App\Models\TherapyGroupMeetingSeat;
use App\Models\User;
use App\Models\Wallet;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;

/**
 * A person deleting their own Akilil account.
 *
 * Sign-in stops immediately. Journal, moods, messages, safety plan and
 * profile details are removed. Payment and payout rows stay, with the
 * personal details stripped, because the law requires those records.
 */
class AccountDeletionService
{
    public function __construct(
        private TwoFactorService $twoFactor,
        private AdminOperations $operations,
        private EarningsService $earnings,
    ) {}

    public function delete(User $user, string $password, ?string $code = null): void
    {
        if ($user->account_deleted_at) {
            return;
        }

        if ($user->hasAnyRole(['admin', 'support', 'moderator'])) {
            throw ValidationException::withMessages([
                'password' => ['Staff accounts cannot be deleted from the app. Ask an admin.'],
            ]);
        }

        if (! Hash::check($password, $user->password)) {
            throw ValidationException::withMessages([
                'password' => ['That password is not correct.'],
            ]);
        }

        if ($user->totp_enabled) {
            $code = trim((string) $code);
            if ($code === '' || ! $this->twoFactor->verifyCode((string) $user->totp_secret, $code)) {
                throw ValidationException::withMessages([
                    'code' => ['Enter the 6-digit code from your authenticator app.'],
                ]);
            }
        }

        $this->refuseWhileMoneyIsLeft($user);

        $teenIds = [];
        if (Schema::hasTable('dependents')) {
            $teenIds = DB::table('dependents')
                ->where('guardian_user_id', $user->id)
                ->whereNotNull('linked_user_id')
                ->pluck('linked_user_id')
                ->all();
        }

        DB::transaction(function () use ($user) {
            $this->erase($user);
        });

        foreach ($teenIds as $teenId) {
            $teen = User::query()->find($teenId);
            if ($teen && ! $teen->account_deleted_at && ! $teen->hasAnyRole(['admin', 'support', 'moderator'])) {
                DB::transaction(fn () => $this->erase($teen));
            }
        }
    }

    /** Nobody loses money by deleting: it has to be used or returned first. */
    private function refuseWhileMoneyIsLeft(User $user): void
    {
        $left = fn (int $cents, ?string $currency = null) => $this->operations->money($cents, $currency);
        $help = ' Or write to hello@akilil.com and we will return it and delete your account.';

        if (Payout::where('professional_user_id', $user->id)->whereIn('status', ['scheduled', 'processing'])->exists()) {
            $why = 'A withdrawal is still on its way to you. Please delete your account once it has arrived.';
        } elseif (($cents = $this->earnings->availableCents($user)) > 0) {
            $why = 'You still have '.$left($cents).' in earnings. Withdraw it first.'.$help;
        } elseif ($this->openBookings($user)->where('user_id', $user->id)->whereColumn('price_cents', '>', 'refunded_cents')->exists()
            || TherapyGroupMeetingSeat::where('user_id', $user->id)->where('status', 'reserved')->where('price_cents', '>', 0)
                ->whereHas('meeting', fn ($q) => $q->where('status', 'scheduled')->where('scheduled_at', '>=', now()))->exists()) {
            $why = 'You have a paid session coming up. Cancel it or attend it first.';
        } elseif (($wallet = Wallet::where('user_id', $user->id)->first()) && $wallet->balance_cents > 0) {
            $why = 'You still have '.$left($wallet->balance_cents, $wallet->currency).' in your wallet. Use it first.'.$help;
        } else {
            return;
        }

        throw ValidationException::withMessages(['password' => [$why]]);
    }

    private function openBookings(User $user): \Illuminate\Database\Eloquent\Builder
    {
        return Appointment::where(fn ($q) => $q->where('user_id', $user->id)->orWhere('professional_user_id', $user->id))
            ->where(fn ($q) => $q->where('status', 'in_progress')
                ->orWhere(fn ($q) => $q->whereIn('status', ['pending', 'confirmed', 'rescheduled'])->where('scheduled_at', '>=', now())));
    }

    private function erase(User $user): void
    {
        // Clients get their money back and both sides are told, while the
        // names are still there.
        $this->openBookings($user)->get()->each(
            fn (Appointment $a) => $this->operations->cancelBooking($a, 'the other person closed their account', $user));
        $groups = TherapyGroup::where('professional_user_id', $user->id);
        TherapyGroupMeeting::whereIn('therapy_group_id', (clone $groups)->select('id'))->where('status', 'scheduled')
            ->get()->each(fn (TherapyGroupMeeting $m) => $this->operations->cancelGroupMeeting($m, 'the host closed their account', $user));
        $groups->update(['is_open' => false]);

        $disk = Storage::disk(config('filesystems.private_disk', 'local'));

        $user->tokens()->delete();
        $user->devices()->delete();
        if (Schema::hasTable('sessions')) {
            DB::table('sessions')->where('user_id', $user->id)->delete();
        }

        $this->deleteWhere('journal_entries', 'user_id', $user->id);
        $this->deleteWhere('mood_logs', 'user_id', $user->id);
        $this->deleteWhere('goals', 'user_id', $user->id);
        $this->deleteWhere('habit_logs', 'user_id', $user->id);
        $this->deleteWhere('habits', 'user_id', $user->id);
        $this->deleteWhere('screenings', 'user_id', $user->id);
        $this->deleteWhere('safety_plans', 'user_id', $user->id);
        $this->deleteWhere('intake_responses', 'user_id', $user->id);
        $this->deleteWhere('community_post_likes', 'user_id', $user->id);
        $this->deleteWhere('community_channel_members', 'user_id', $user->id);
        $this->deleteWhere('notifications', 'notifiable_id', $user->id, ['notifiable_type' => User::class]);
        $this->deleteWhere('payout_accounts', 'user_id', $user->id);
        $this->deleteWhere('availability_slot_rules', 'user_id', $user->id);
        $this->deleteWhere('availability_blocks', 'user_id', $user->id);

        if (Schema::hasTable('vents')) {
            foreach (DB::table('vents')->where('author_user_id', $user->id)->get(['id', 'voice_path']) as $vent) {
                if ($vent->voice_path) {
                    $disk->delete($vent->voice_path);
                }
            }
            DB::table('vents')->where('author_user_id', $user->id)->delete();
        }

        if (Schema::hasTable('messages')) {
            foreach (DB::table('messages')->where('sender_id', $user->id)->get(['id', 'media_path']) as $message) {
                if ($message->media_path) {
                    $disk->delete($message->media_path);
                }
            }
            DB::table('messages')->where('sender_id', $user->id)->update([
                'content_encrypted' => null,
                'media_path' => null,
                'media_size_bytes' => null,
                'is_deleted' => true,
                'updated_at' => now(),
            ]);
        }

        if (Schema::hasTable('community_posts')) {
            DB::table('community_posts')->where('author_id', $user->id)->update([
                'content' => '',
                'media' => null,
                'updated_at' => now(),
            ]);
        }
        if (Schema::hasTable('community_comments')) {
            DB::table('community_comments')->where('author_id', $user->id)->update([
                'content' => '',
                'updated_at' => now(),
            ]);
        }

        if (Schema::hasTable('ratings_reviews')) {
            DB::table('ratings_reviews')->where('client_user_id', $user->id)->update([
                'comment' => null,
                'is_anonymous' => true,
                'updated_at' => now(),
            ]);
        }

        if (Schema::hasTable('session_notes')) {
            DB::table('session_notes')->where('client_user_id', $user->id)->update([
                'notes' => '',
                'action_items' => null,
                'updated_at' => now(),
            ]);
        }

        if (Schema::hasTable('crisis_flags')) {
            $flagUpdate = ['updated_at' => now()];
            if (Schema::hasColumn('crisis_flags', 'user_message')) {
                $flagUpdate['user_message'] = null;
            }
            if (Schema::hasColumn('crisis_flags', 'contact_phone')) {
                $flagUpdate['contact_phone'] = null;
            }
            DB::table('crisis_flags')->where('user_id', $user->id)->update($flagUpdate);
        }

        if (Schema::hasTable('professional_documents')) {
            foreach (DB::table('professional_documents')->where('user_id', $user->id)->get(['file_path']) as $doc) {
                if ($doc->file_path) {
                    $disk->delete($doc->file_path);
                }
            }
            DB::table('professional_documents')->where('user_id', $user->id)->delete();
        }

        if ($user->professionalProfile) {
            $user->professionalProfile->update([
                'bio' => null,
                'intro_video_url' => null,
                'is_accepting_clients' => false,
                'verification_status' => 'revoked',
                'badge_active' => false,
            ]);
            $user->professionalProfile->delete();
        }

        if (Schema::hasTable('dependents')) {
            DB::table('dependents')->where('guardian_user_id', $user->id)->update([
                'name' => 'Deleted',
                'care_notes' => null,
                'updated_at' => now(),
            ]);
        }

        if ($user->avatar_path) {
            $disk->delete($user->avatar_path);
            Storage::disk('public')->delete($user->avatar_path);
        }

        $user->forceFill([
            'name' => 'Deleted account',
            'email' => 'deleted-'.$user->id.'-'.Str::lower(Str::random(8)).'@deleted.akilil.invalid',
            'phone' => null,
            'password' => Str::password(32),
            'avatar_path' => null,
            'gender' => null,
            'date_of_birth' => null,
            'totp_secret' => null,
            'totp_enabled' => false,
            'totp_recovery_codes' => null,
            'totp_confirmed_at' => null,
            'account_deleted_at' => now(),
        ])->save();

        $user->delete();
    }

    private function deleteWhere(string $table, string $column, int $id, array $extra = []): void
    {
        if (! Schema::hasTable($table) || ! Schema::hasColumn($table, $column)) {
            return;
        }
        $query = DB::table($table)->where($column, $id);
        foreach ($extra as $key => $value) {
            $query->where($key, $value);
        }
        $query->delete();
    }
}
