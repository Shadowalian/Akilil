<?php

namespace App\Services;

use App\Models\ProfessionalProfile;
use App\Models\User;
use App\Notifications\AdminMessageNotification;
use App\Notifications\ApplicationReceivedNotification;
use App\Notifications\ProfessionalVerifiedNotification;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Notification;
use Illuminate\Validation\ValidationException;

/**
 * How someone becomes a professional: they send their experience and papers
 * (pending → in_review), and an admin approves or declines. After a decline
 * they can fix it and send it again.
 */
class ProfessionalApplication
{
    public const MIN_TEXT = 40;

    /** Papers that prove the work, by pillar. */
    private const PROOF = [
        'psychiatry' => ['professional_license', 'degree'],
        'default'    => ['professional_license', 'degree', 'certification', 'other'],
    ];

    public const LABELS = [
        'experience_years'   => 'Years of experience',
        'experience_summary' => 'Your experience',
        'bio'                => 'About you',
        'phone'              => 'Phone number',
        'government_id'      => 'Government ID',
        'proof'              => 'Proof of your profession',
    ];

    /** @return list<string> */
    public static function proofTypes(?string $pillar): array
    {
        return self::PROOF[$pillar] ?? self::PROOF['default'];
    }

    /** @return list<string> keys of LABELS still missing */
    public function missing(ProfessionalProfile $profile): array
    {
        $papers = $profile->documents()->whereNotIn('review_status', ['rejected', 'reupload_required'])->pluck('document_type');

        return array_keys(array_filter([
            'experience_years'   => (int) $profile->experience_years < 1,
            'experience_summary' => mb_strlen(trim((string) $profile->experience_summary)) < self::MIN_TEXT,
            'bio'                => mb_strlen(trim((string) $profile->bio)) < self::MIN_TEXT,
            'phone'              => ! $profile->user?->phone,
            'government_id'      => ! $papers->contains('government_id'),
            'proof'              => $papers->intersect(self::proofTypes($profile->category?->slug))->isEmpty(),
        ]));
    }

    /** @param array{category_id:int, experience_years:int, experience_summary:string, bio:string, phone:string} $data */
    public function submit(User $user, array $data): ProfessionalProfile
    {
        $profile = DB::transaction(function () use ($user, $data) {
            $profile = ProfessionalProfile::where('user_id', $user->id)->lockForUpdate()->firstOrFail();
            abort_unless(in_array($profile->verification_status, ['pending', 'rejected'], true), 422, 'Your application has already been sent.');

            $user->forceFill(['phone' => $data['phone']])->save();
            unset($data['phone']);
            $profile->fill($data)->save();

            $missing = $this->missing($profile->load('category')->setRelation('user', $user));
            if ($missing) {
                throw ValidationException::withMessages(array_map(
                    fn ($label) => ["{$label} is missing."],
                    array_intersect_key(self::LABELS, array_flip($missing)),
                ));
            }
            $profile->update([
                'verification_status' => 'in_review', 'is_accepting_clients' => false, 'badge_active' => false,
                'application_submitted_at' => now(), 'review_note' => null,
            ]);

            return $profile;
        });

        $staff = User::whereHas('roles', fn ($q) => $q->whereIn('name', ['admin', 'support']))->get();
        Notification::send($staff, new ApplicationReceivedNotification($profile));
        $user->notify(new AdminMessageNotification(
            'We received your application',
            'Thank you. Our team will read it and check your papers. We will write to you as soon as we decide, and until then clients cannot see or book you.',
        ));

        return $profile;
    }

    public function approve(ProfessionalProfile $profile, ?int $adminId): void
    {
        DB::transaction(function () use ($profile, $adminId) {
            $row = ProfessionalProfile::whereKey($profile->id)->lockForUpdate()->firstOrFail();
            // Someone whose badge was taken away was checked before.
            if ($row->verification_status !== 'revoked') {
                if ($row->verification_status !== 'in_review') {
                    throw ValidationException::withMessages(['status' => 'They have not sent an application to approve.']);
                }
                if ($missing = $this->missing($row)) {
                    throw ValidationException::withMessages(['status' => 'Still missing: '.implode(', ', array_map(fn ($k) => self::LABELS[$k], $missing)).'.']);
                }
            }
            $row->update([
                'verification_status' => 'approved', 'badge_active' => true, 'badge_issued_at' => now(),
                'badge_issued_by' => $adminId, 'is_accepting_clients' => true, 'review_note' => null,
            ]);
        });
        $profile->refresh();
        $profile->user?->notify(new ProfessionalVerifiedNotification($profile));
    }

    public function decline(ProfessionalProfile $profile, string $reason): void
    {
        DB::transaction(function () use ($profile, $reason) {
            $row = ProfessionalProfile::whereKey($profile->id)->lockForUpdate()->firstOrFail();
            if (! in_array($row->verification_status, ['pending', 'in_review'], true)) {
                throw ValidationException::withMessages(['status' => 'This application has already been decided.']);
            }
            $row->update(['verification_status' => 'rejected', 'is_accepting_clients' => false, 'badge_active' => false, 'review_note' => $reason]);
        });
        $profile->refresh();
        $profile->user?->notify(new AdminMessageNotification(
            'Your Akilil application was not approved',
            "Reason: {$reason}\n\nYou can correct it in Akilil Pro and send it again.",
        ));
    }
}
