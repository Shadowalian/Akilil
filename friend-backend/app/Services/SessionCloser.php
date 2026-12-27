<?php

namespace App\Services;

use App\Models\Appointment;
use App\Notifications\BookingCancelledNotification;
use Illuminate\Support\Facades\DB;

/**
 * Ends sessions and settles the money: when the professional taps "End", and
 * for the sessions nobody ended because the app was closed or nobody came.
 */
class SessionCloser
{
    private const OPEN = ['confirmed', 'in_progress'];

    public function __construct(private EarningsService $earnings, private WalletService $wallet) {}

    /** The session took place. Safe to call twice: it is only paid and counted once. */
    public function complete(Appointment $appt, ?\DateTimeInterface $endedAt = null): void
    {
        $this->settle($appt, 'completed', $endedAt ?? now());
    }

    /** Settle every session whose room has locked without anyone ending it. */
    public function closeForgotten(int $limit = 200): int
    {
        $closed = 0;
        Appointment::with('callSession')
            ->whereIn('status', self::OPEN)
            ->where('scheduled_at', '<', now()->subMinutes(Appointment::JOIN_CLOSES_AFTER_MINUTES))
            ->orderBy('scheduled_at')
            ->limit($limit)
            ->get()
            ->filter(fn (Appointment $a) => $a->joinState() === 'ended')
            ->each(function (Appointment $a) use (&$closed) {
                $call = $a->callSession;
                $end = $a->scheduled_at->copy()->addMinutes($a->duration_minutes ?: 50);
                // Calls from before attendance was kept: someone opened the room.
                $unknown = $call && ! $call->host_joined_at && ! $call->client_joined_at;

                match (true) {
                    $unknown, $call?->host_joined_at && $call->client_joined_at => $this->complete($a, $end),
                    // The professional kept the time free; the session counts as used.
                    (bool) $call?->host_joined_at => $this->settle($a, 'no_show', $end),
                    default => $this->hostNeverCame($a, $end),
                };
                $closed++;
            });

        return $closed;
    }

    private function settle(Appointment $appt, string $status, \DateTimeInterface $endedAt): void
    {
        DB::transaction(function () use ($appt, $status, $endedAt) {
            $now = Appointment::whereKey($appt->id)->lockForUpdate()->value('status');
            if (! in_array($now, [...self::OPEN, 'pending'], true)) {
                return;
            }
            $call = $appt->callSession;
            $call?->update([
                'ended_at'         => $endedAt,
                'duration_seconds' => $call->started_at ? max(0, (int) $call->started_at->diffInSeconds($endedAt)) : null,
                'status'           => 'completed',
            ]);
            $appt->update(['status' => $status, 'ended_at' => $endedAt]);
            $this->earnings->record($appt->professional, 'session', (int) $appt->price_cents, $appt, $appt->currency);
            if ($status === 'completed') {
                $appt->professionalProfile?->increment('sessions_completed');
            }
        });
    }

    /** Nobody was there to give the session: the client gets everything back. */
    private function hostNeverCame(Appointment $appt, \DateTimeInterface $end): void
    {
        $paid = (int) $appt->price_cents;
        $changed = DB::transaction(function () use ($appt, $end, $paid) {
            $now = Appointment::whereKey($appt->id)->lockForUpdate()->value('status');
            if (! in_array($now, self::OPEN, true)) {
                return false;
            }
            $appt->callSession?->update(['ended_at' => $end, 'status' => 'completed']);
            $appt->update($paid === 0 ? ['status' => 'no_show', 'ended_at' => $end] : [
                'status'              => 'cancelled',
                'cancelled_at'        => now(),
                'cancelled_by'        => $appt->professional_user_id,
                'cancellation_reason' => 'professional_absent',
                'refunded_cents'      => $paid,
            ]);
            if ($paid > 0) {
                $this->wallet->credit($appt->client, $paid, $appt->currency, 'refund', $appt, 'full_refund');
            }

            return true;
        });

        if ($changed && $paid > 0) {
            $appt->client?->notify(new BookingCancelledNotification($appt));
            $appt->professional?->notify(new BookingCancelledNotification($appt));
        }
    }
}
