<?php

namespace App\Console\Commands;

use App\Models\User;
use App\Services\Push\FcmClient;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Str;

/**
 * Says whether this server is ready for real people, in plain words.
 * Exits 1 while anything is FAIL, so a deploy script can stop on it.
 */
class ProductionCheck extends Command
{
    protected $signature = 'akilil:check
        {--mail= : Also send a test email to this address}
        {--offline : Skip the checks that contact other servers}';

    protected $description = 'Check that this server is set up safely for launch';

    /** Public Jitsi servers: strangers run them, and they cannot verify our tokens. */
    private const PUBLIC_JITSI = ['meet.jit.si', '8x8.vc', 'meet.ffmuc.net', 'jitsi.riot.im'];

    private int $failures = 0;

    private int $warnings = 0;

    public function handle(FcmClient $fcm): int
    {
        $this->app();
        $this->staff();
        $this->mail();
        $this->video();
        $this->push($fcm);
        $this->payments();
        $this->workers();
        $this->backups();

        $this->newLine();
        if ($this->failures > 0) {
            $this->error("Not ready: {$this->failures} to fix, {$this->warnings} to look at.");

            return self::FAILURE;
        }
        $this->info('Ready.'.($this->warnings ? " {$this->warnings} to look at." : ''));

        return self::SUCCESS;
    }

    private function app(): void
    {
        $this->check(app()->environment('production'), 'APP_ENV is production');
        $this->check(! config('app.debug'), 'Debug pages are off', 'Set APP_DEBUG=false: error pages would show secrets.');
        $this->check(strlen((string) config('app.key')) > 20, 'APP_KEY is set', 'Run php artisan key:generate once, then never change it: it decrypts journals and messages.');
        $this->check($this->isHttps(config('app.url')), 'APP_URL is https', 'Set APP_URL=https://your-domain.');
        $this->check(! config('akilil.demo_mode'), 'Demo mode is off');
        $this->check(config('session.secure') === true, 'Admin cookies are https-only', 'Set SESSION_SECURE_COOKIE=true.');
        $this->check(is_writable(storage_path('logs')) && is_writable(storage_path('framework')), 'Storage is writable');
        try {
            DB::connection()->getPdo();
            $this->check(true, 'Database answers');
        } catch (\Throwable $e) {
            $this->check(false, 'Database answers', $e->getMessage());
        }
    }

    private function staff(): void
    {
        $this->check((bool) config('akilil.admin.require_2fa'), 'Staff must use two-step sign-in', 'Set ADMIN_REQUIRE_2FA=true.');
        try {
            $admins = User::role('admin')->get();
        } catch (\Throwable) {
            $admins = collect();
        }
        $this->check($admins->isNotEmpty(), 'There is an admin', 'Set BOOTSTRAP_ADMIN_EMAIL and BOOTSTRAP_ADMIN_PASSWORD, then run php artisan db:seed --force.');
        if ($admins->isEmpty()) {
            return;
        }

        $known = array_filter(['changeme-9k2x', 'password', 'CandyPass1']);
        $weak = $admins->filter(fn (User $u) => collect($known)->contains(fn ($p) => Hash::check($p, $u->password)));
        $this->check($weak->isEmpty(), 'No admin uses a default password', 'Change the password of: '.$weak->pluck('email')->implode(', '));

        $first = (string) config('akilil.admin.bootstrap_password');
        if ($first !== '') {
            $unchanged = $admins->contains(fn (User $u) => Hash::check($first, $u->password));
            $this->check(! $unchanged, 'The first admin changed their password', 'Sign in at /admin, open your profile and choose a new one. Then delete BOOTSTRAP_ADMIN_PASSWORD from .env.', warnOnly: true);
        }
        $this->check($admins->every(fn (User $u) => $u->totp_enabled), 'Every admin has set up two-step sign-in', 'They are asked for it at the next sign-in.', warnOnly: true);
    }

    private function mail(): void
    {
        $mailer = (string) config('mail.default');
        $sends = ! in_array($mailer, ['log', 'array', ''], true)
            && ($mailer !== 'smtp' || (string) config('mail.mailers.smtp.host') !== '')
            && ($mailer !== 'brevo' || (string) config('services.brevo.key') !== '');
        $this->check($sends, 'Email is really sent', 'MAIL_MAILER is "'.$mailer.'" without a mail server: password codes and reminders reach nobody. Set MAIL_MAILER=brevo and BREVO_API_KEY, or MAIL_HOST, MAIL_USERNAME and MAIL_PASSWORD.');
        $from = (string) config('mail.from.address');
        $this->check($from !== '' && ! Str::endsWith($from, ['example.com', '.test']), 'Email has a real sender address', 'Set MAIL_FROM_ADDRESS.');

        if ($to = $this->option('mail')) {
            try {
                Notification::route('mail', $to)->notifyNow(new \App\Notifications\HelloNotification);
                $this->check(true, "Test email handed over for {$to}");
            } catch (\Throwable $e) {
                $this->check(false, 'Test email', $e->getMessage());
            }
        }
    }

    private function video(): void
    {
        $url = (string) config('jitsi.base_url');
        $host = (string) parse_url($url, PHP_URL_HOST);
        $this->check($this->isHttps($url), 'Video address is https', 'Set JITSI_BASE_URL=https://meet.your-domain. Phones refuse camera and microphone without it.');
        $this->check($host !== '' && ! in_array($host, self::PUBLIC_JITSI, true), 'Video runs on your own server', "{$host} is a public server run by strangers. Counselling calls must not go through it.");
        $this->check((bool) config('jitsi.use_jwt'), 'Video rooms need a signed token', 'Set JITSI_USE_JWT=true, or anyone who learns a room name can walk in.');
        $this->check(strlen((string) config('jitsi.jwt.secret')) >= 32 && ! Str::startsWith((string) config('jitsi.jwt.secret'), 'change-me'), 'Video token secret is strong', 'JITSI_JWT_SECRET needs 32+ random characters, equal to JWT_APP_SECRET on the video server.');
        $this->check((bool) config('jitsi.webhook_secret'), 'Video webhook secret is set', 'Set JITSI_WEBHOOK_SECRET.');
        $origins = (array) config('jitsi.allowed_iframe_origins');
        $this->check($origins !== [] && ! in_array('*', $origins, true), 'Only your sites may embed video', 'Set JITSI_ALLOWED_IFRAME_ORIGINS to your https domain, not *.');

        if ($host && ! $this->option('offline')) {
            try {
                $ok = Http::timeout(10)->get(rtrim($url, '/').'/config.js')->successful();
                $this->check($ok, 'Video server answers with a valid certificate', "{$url}/config.js did not load.");
            } catch (\Throwable $e) {
                $this->check(false, 'Video server answers with a valid certificate', $e->getMessage());
            }
        }
    }

    private function push(FcmClient $fcm): void
    {
        $this->check($fcm->isConfigured(), 'Phone notifications are configured', 'Save the Firebase service account file and set FCM_SERVICE_ACCOUNT_JSON_PATH. Until then reminders go by email and in the app only.');
        if ($fcm->isConfigured() && ! $this->option('offline')) {
            try {
                $fcm->accessToken();
                $this->check(true, 'Firebase accepts the service account');
            } catch (\Throwable $e) {
                $this->check(false, 'Firebase accepts the service account', $e->getMessage());
            }
        }
    }

    private function payments(): void
    {
        $mode = (string) config('akilil.payments_mode');
        $this->check($mode !== 'test', 'Payments are live', 'PAYMENTS_MODE=test: no real money moves.', warnOnly: true);
        if ($mode !== 'test') {
            try {
                $this->check(! \App\Services\Payments\TestMoney::exists(), 'No test money is left', 'Payments stay off until you run php artisan akilil:clear-test-money.');
            } catch (\Throwable) {
                $this->check(false, 'Payment tables exist', 'Run php artisan migrate --force.');
            }
        }
    }

    private function workers(): void
    {
        $this->check(config('queue.default') !== 'sync', 'Background jobs are queued', 'Set QUEUE_CONNECTION=database.');
        $beat = Cache::get('akilil:scheduler-beat');
        $this->check($beat && now()->timestamp - (int) $beat < 300, 'Scheduler is running', 'The scheduler service has not reported in the last 5 minutes.');
        try {
            $oldest = DB::table('jobs')->whereNull('reserved_at')->where('available_at', '<', now()->subMinutes(5)->timestamp)->count();
            $this->check($oldest === 0, 'Queue worker keeps up', "{$oldest} jobs have waited over 5 minutes. Is the queue service running?");
            $failed = DB::table('failed_jobs')->where('failed_at', '>', now()->subDay())->count();
            $this->check($failed === 0, 'No failed jobs in the last day', "{$failed} failed. See php artisan queue:failed.", warnOnly: true);
        } catch (\Throwable) {
            $this->check(false, 'Queue tables exist', 'Run php artisan migrate --force.');
        }
    }

    private function backups(): void
    {
        // deploy/backup.sh writes this file after each good backup.
        $stamp = storage_path('app/last-backup');
        $at = is_file($stamp) ? (int) trim((string) file_get_contents($stamp)) : 0;
        $this->check($at > now()->subHours(26)->timestamp, 'A backup was made in the last day', 'See the backup service in deploy/docker-compose.yml.');
    }

    private function isHttps(mixed $url): bool
    {
        $host = (string) parse_url((string) $url, PHP_URL_HOST);

        // A bare IP address cannot have a certificate phones trust.
        return str_starts_with((string) $url, 'https://') && ! filter_var($host, FILTER_VALIDATE_IP);
    }

    private function check(bool $ok, string $what, string $fix = '', bool $warnOnly = false): void
    {
        if ($ok) {
            $this->line("  <info>OK</info>    {$what}");

            return;
        }
        $warnOnly ? $this->warnings++ : $this->failures++;
        $this->line(($warnOnly ? '  <comment>LOOK</comment>  ' : '  <error>FAIL</error>  ').$what.($fix !== '' ? "\n        {$fix}" : ''));
    }
}
