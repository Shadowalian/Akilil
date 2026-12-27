<?php

namespace Tests\Feature\Console;

use App\Models\User;
use App\Services\JitsiService;
use Firebase\JWT\JWT;
use Firebase\JWT\Key;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Hash;
use Spatie\Permission\Models\Role;
use Tests\TestCase;

class ProductionCheckTest extends TestCase
{
    use RefreshDatabase;

    public function test_an_unsafe_server_is_refused_with_reasons(): void
    {
        config([
            'app.url' => 'http://203.0.113.9', 'mail.default' => 'log', 'akilil.admin.require_2fa' => false,
            'jitsi.base_url' => 'https://meet.ffmuc.net', 'jitsi.use_jwt' => false, 'jitsi.allowed_iframe_origins' => ['*'],
        ]);

        $this->artisan('akilil:check --offline')
            ->expectsOutputToContain('APP_URL=https')
            ->expectsOutputToContain('without a mail server')
            ->expectsOutputToContain('public server run by strangers')
            ->expectsOutputToContain('JITSI_USE_JWT=true')
            ->expectsOutputToContain('not *')
            ->expectsOutputToContain('Not ready')
            ->assertExitCode(1);
    }

    public function test_a_well_set_up_server_passes(): void
    {
        $key = tempnam(sys_get_temp_dir(), 'fcm');
        file_put_contents($key, json_encode(['project_id' => 'p', 'client_email' => 'e', 'private_key' => 'k']));
        Role::findOrCreate('admin', 'web');
        User::factory()->create(['password' => Hash::make('a-long-unique-one'), 'totp_enabled' => true])->assignRole('admin');
        Cache::put('akilil:scheduler-beat', now()->timestamp);
        $stamp = storage_path('app/last-backup');
        $had = is_file($stamp) ? file_get_contents($stamp) : null;
        file_put_contents($stamp, (string) now()->timestamp);
        $this->app['env'] = 'production';
        config([
            'app.url' => 'https://akilil.example.org', 'app.debug' => false, 'session.secure' => true, 'akilil.demo_mode' => false,
            'mail.default' => 'smtp', 'mail.mailers.smtp.host' => 'smtp.example.org', 'mail.from.address' => 'hello@akilil.example.org', 'queue.default' => 'database',
            'akilil.admin.require_2fa' => true, 'services.fcm.service_account' => $key, 'akilil.payments_mode' => 'live',
            'jitsi.base_url' => 'https://meet.akilil.example.org', 'jitsi.use_jwt' => true, 'jitsi.jwt.secret' => str_repeat('s', 40),
            'jitsi.webhook_secret' => 'x', 'jitsi.allowed_iframe_origins' => ['https://akilil.example.org'],
        ]);

        try {
            $this->artisan('akilil:check --offline')->expectsOutputToContain('Ready.')->assertExitCode(0);
        } finally {
            unlink($key);
            $had === null ? unlink($stamp) : file_put_contents($stamp, $had);
        }
    }

    public function test_video_token_hides_the_email_and_lasts_until_the_room_closes(): void
    {
        config(['jitsi.use_jwt' => true, 'jitsi.jwt.secret' => str_repeat('s', 40), 'jitsi.jwt.app_id' => 'akilil']);
        $user = User::factory()->create(['name' => 'Hana', 'email' => 'hana@example.org']);
        $closes = now()->addHours(5);

        $token = app(JitsiService::class)->issueToken($user, 'akilil-1-x', false, 'consult', $closes);
        $claims = JWT::decode($token, new Key(str_repeat('s', 40), 'HS256'));

        $this->assertSame($closes->timestamp, $claims->exp);
        $this->assertSame('akilil-1-x', $claims->room);
        $this->assertSame('false', $claims->context->user->moderator);
        $this->assertStringNotContainsString('hana@example.org', json_encode($claims));
    }
}
