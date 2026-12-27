<?php

use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Schedule;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

// Task 5 — purge expired vents every 5 minutes.
Schedule::command('friend:vents:purge-expired')
    ->everyFiveMinutes()
    ->withoutOverlapping();

// Drop expired API tokens (lifetime set by SANCTUM_TOKEN_LIFETIME_MINUTES).
Schedule::command('sanctum:prune-expired --hours=24')->daily();

// `php artisan akilil:check` reads this to tell whether the scheduler is alive.
Schedule::call(fn () => \Illuminate\Support\Facades\Cache::put('akilil:scheduler-beat', now()->timestamp, 3600))
    ->everyMinute()
    ->name('scheduler-beat');

// Phones that have not opened the app for 90 days: their tokens are dead.
Schedule::call(fn () => \App\Models\Device::where('last_seen_at', '<', now()->subDays(90))->delete())
    ->daily()
    ->name('prune-devices');

Schedule::command('queue:prune-failed --hours=720')->daily();

// The file cache never removes what has expired (request counters, mostly).
Schedule::call(function () {
    $dir = config('cache.stores.file.path');
    if (config('cache.default') !== 'file' || ! is_dir($dir)) {
        return;
    }
    foreach (\Illuminate\Support\Facades\File::allFiles($dir) as $file) {
        // Each file starts with the time it stops being valid.
        if ((int) @file_get_contents($file->getPathname(), false, null, 0, 10) < time()) {
            @unlink($file->getPathname());
        }
    }
})->dailyAt('01:30')->name('prune-file-cache');

// Payments and withdrawals still waiting for an answer: ask the provider, in
// case the webhook never came or the person closed the app after paying.
Schedule::call(function () {
    $quietly = function (callable $check) {
        try {
            $check();
        } catch (\App\Services\Payments\GatewayException) {
            // Logged by the gateway; the next run tries again.
        }
    };
    \App\Models\Payout::where('status', 'processing')->whereNotNull('gateway_payout_id')
        ->where('created_at', '<', now()->subMinute())->limit(100)->get()
        ->each(fn ($p) => $quietly(fn () => app(\App\Services\WithdrawalService::class)->refresh($p)));
    \App\Models\Transaction::where('type', 'topup')->where('status', 'pending')->whereNotNull('gateway_reference')
        ->whereBetween('created_at', [now()->subDay(), now()->subMinutes(2)])->latest()->limit(100)->pluck('gateway_reference')
        ->each(fn ($r) => $quietly(fn () => app(\App\Services\WalletService::class)->settleTopup($r)));
})->everyFiveMinutes()->name('check-payments')->withoutOverlapping();

// Calls and broadcasts the host left without ending: close them, so nothing
// says "Live" when nobody is there.
Schedule::call(function () {
    \App\Models\TherapyGroupMeeting::with('group.professional')->where('status', 'live')->get()
        ->filter->isForgotten()->each->close();
    \App\Models\LiveStream::where('status', 'live')->get()
        ->filter->isForgotten()->each(fn ($s) => app(\App\Services\LiveFeedService::class)->finish($s));
})->everyFiveMinutes()->name('close-forgotten-calls')->withoutOverlapping();

// Sessions nobody ended: pay the professional who came, refund the client of
// one who did not.
Schedule::call(fn () => app(\App\Services\SessionCloser::class)->closeForgotten())
    ->everyFiveMinutes()
    ->name('close-forgotten-sessions')
    ->withoutOverlapping();
