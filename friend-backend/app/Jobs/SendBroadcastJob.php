<?php

namespace App\Jobs;

use App\Models\User;
use App\Notifications\AdminMessageNotification;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Queue\InteractsWithQueue;

class SendBroadcastJob implements ShouldQueue
{
    use Dispatchable, InteractsWithQueue, Queueable;

    public int $timeout = 600;

    public const AUDIENCES = [
        'clients'       => 'All clients',
        'professionals' => 'All professionals',
        'pending_pros'  => 'Professionals waiting for verification',
        'everyone'      => 'Everyone',
    ];

    public function __construct(public string $audience, public string $subject, public string $body) {}

    public static function query(string $audience): Builder
    {
        $q = User::query()->whereDoesntHave('roles');

        return match ($audience) {
            'clients'       => $q->where('role', 'user'),
            'professionals' => $q->where('role', 'professional'),
            'pending_pros'  => $q->where('role', 'professional')
                ->whereHas('professionalProfile', fn ($p) => $p->whereIn('verification_status', ['pending', 'in_review'])),
            default         => $q,
        };
    }

    public function handle(): void
    {
        static::query($this->audience)->chunkById(200, function ($users) {
            foreach ($users as $user) {
                $user->notify(new AdminMessageNotification($this->subject, $this->body));
            }
        });
    }
}
