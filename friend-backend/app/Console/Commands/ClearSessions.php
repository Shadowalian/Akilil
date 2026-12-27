<?php

namespace App\Console\Commands;

use App\Models\Appointment;
use App\Models\CallSession;
use App\Models\Transaction;
use App\Services\AdminOperations;
use Illuminate\Console\Command;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Facades\DB;

class ClearSessions extends Command
{
    protected $signature = 'akilil:clear-sessions {--force : Do not ask}';

    protected $description = 'Remove every one-to-one session from both apps. Unfinished paid ones are refunded first.';

    private const OPEN = ['pending', 'confirmed', 'rescheduled', 'in_progress'];

    public function handle(AdminOperations $operations): int
    {
        $total = Appointment::count();
        $upcoming = Appointment::whereIn('status', self::OPEN)->where('scheduled_at', '>', now())->count();
        $this->info("{$total} sessions. {$upcoming} still to come. {$this->paidAndUnfinished()->count()} paid and unfinished, to be refunded.");
        if ($total === 0) {
            return self::SUCCESS;
        }
        if (! $this->option('force') && ! $this->confirm('Remove all of them from both apps?')) {
            return self::FAILURE;
        }

        // All or nothing: never leave someone refunded but still booked.
        DB::transaction(function () use ($operations) {
            $reason = 'all sessions were cleared';
            $this->paidAndUnfinished()->get()->each(fn (Appointment $a) => $operations->cancelBooking($a, $reason));
            // Anyone still expecting a free session is told. Old ones go quietly.
            Appointment::whereIn('status', self::OPEN)->where('scheduled_at', '>', now())->where('price_cents', 0)
                ->get()->each(fn (Appointment $a) => $operations->cancelBooking($a, $reason));

            // Soft delete: gone from the apps, while notes, reviews and the
            // payment history keep the booking they belong to.
            CallSession::query()->delete();
            Appointment::query()->delete();
        });
        $this->info('Done. Every session is gone from both apps.');

        return self::SUCCESS;
    }

    /** Has a price and money really was taken: test bookings can have only the price. */
    private function paidAndUnfinished(): Builder
    {
        return Appointment::whereIn('status', self::OPEN)
            ->whereColumn('price_cents', '>', 'refunded_cents')
            ->whereIn('id', Transaction::where('type', 'payment')->where('status', 'succeeded')
                ->where('reference_type', (new Appointment)->getMorphClass())->select('reference_id'));
    }
}
