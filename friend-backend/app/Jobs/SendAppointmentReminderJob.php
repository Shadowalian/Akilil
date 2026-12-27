<?php

namespace App\Jobs;

use App\Models\Appointment;
use App\Notifications\AppointmentReminderNotification;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Queue\InteractsWithQueue;
use Illuminate\Queue\SerializesModels;
use Illuminate\Support\Facades\Cache;

class SendAppointmentReminderJob implements ShouldQueue
{
    use Dispatchable, InteractsWithQueue, Queueable, SerializesModels;

    public int $tries = 3;
    public int $backoff = 60;

    public function __construct(public int $appointmentId, public string $kind) {}

    /** Minutes before the start. */
    private const KINDS = [
        'reminder_24h' => 24 * 60,
        'reminder_1h' => 60,
        'reminder_10m' => 10,
        'session_started' => 0,
    ];

    /** Queue every reminder still ahead for a newly booked or moved session. */
    public static function schedule(Appointment $appt): void
    {
        foreach (self::KINDS as $kind => $minutes) {
            $due = $appt->scheduled_at->copy()->subMinutes($minutes);
            if ($due->isFuture()) {
                self::dispatch($appt->id, $kind)->delay($due);
            }
        }
    }

    public function handle(): void
    {
        $appt = Appointment::find($this->appointmentId);
        // Somebody already in the room does not make it less true for the other.
        $live = in_array($this->kind, ['reminder_10m', 'session_started'], true) ? ['in_progress'] : [];
        if (! $appt || ! in_array($appt->status, ['pending', 'confirmed', ...$live], true)) {
            return;     // appointment cancelled or completed; drop the reminder
        }
        if ($appt->awaitsProfessional()) {
            return;     // not agreed yet; accepting queues its own reminders
        }
        if (! $appt->scheduled_at || ! $this->isDue($appt)) {
            return;     // moved to another time, or the worker was down too long
        }
        // Moved away and back again leaves two jobs for one time: send once.
        if (! Cache::add("reminder:{$appt->id}:{$this->kind}:{$appt->scheduled_at->timestamp}", 1, now()->addDays(2))) {
            return;
        }
        // Everyone with a seat: both sides, plus accepted partners and family.
        collect([$appt->client, $appt->professional, $appt->dependent?->linkedUser])
            ->concat($appt->participants()->where('status', 'accepted')->with('user')->get()->pluck('user'))
            ->filter()
            ->unique('id')
            ->each(fn ($user) => $user->notify(new AppointmentReminderNotification($appt, $this->kind)));
    }

    /** Only send while the words are still true ("tomorrow", "starts soon"). */
    private function isDue(Appointment $appt): bool
    {
        $minutes = now()->diffInMinutes($appt->scheduled_at, false);

        return match ($this->kind) {
            'session_started' => $minutes >= -5 && $minutes <= 1,
            'reminder_10m' => $minutes >= 2 && $minutes <= 11,
            'reminder_1h' => $minutes >= 11 && $minutes <= 65,
            default => $minutes >= 20 * 60 && $minutes <= 24 * 60 + 5,
        };
    }
}