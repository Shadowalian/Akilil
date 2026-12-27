<?php

namespace Tests\Feature\Push;

use App\Models\User;
use App\Notifications\PasswordResetCodeNotification;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\Http;
use Symfony\Component\Mailer\Exception\TransportException;
use Tests\TestCase;

class BrevoMailTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        config([
            'mail.default' => 'brevo', 'services.brevo.key' => 'xkeysib-test',
            'mail.from' => ['address' => 'hello@akilil.app', 'name' => 'Akilil'], 'queue.default' => 'sync',
        ]);
    }

    public function test_a_forgotten_password_code_goes_out_through_brevo(): void
    {
        Http::fake(['api.brevo.com/*' => Http::response(['messageId' => '<1@brevo>'], 201)]);
        User::factory()->create(['email' => 'hana@example.org']);

        $this->postJson('/api/auth/forgot-password', ['email' => 'hana@example.org'])->assertOk();

        Http::assertSent(fn (Request $r) => $r->url() === 'https://api.brevo.com/v3/smtp/email'
            && $r->hasHeader('api-key', 'xkeysib-test')
            && $r['sender'] === ['email' => 'hello@akilil.app', 'name' => 'Akilil']
            && $r['to'][0]['email'] === 'hana@example.org'
            && preg_match('/\b\d{6}\b/', $r['textContent']) === 1
            && str_contains($r['htmlContent'], '<'));
    }

    public function test_a_refusal_fails_so_the_queue_tries_again(): void
    {
        Http::fake(['api.brevo.com/*' => Http::response(['message' => 'sender not valid'], 400)]);
        $this->expectException(TransportException::class);
        $this->expectExceptionMessage('sender not valid');
        User::factory()->create()->notifyNow(new PasswordResetCodeNotification('123456', 'https://akilil.app/reset-password?t=x'));
    }
}
