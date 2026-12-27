<?php

namespace Tests\Feature\Push;

use App\Models\CrisisFlag;
use App\Models\User;
use App\Notifications\AdminMessageNotification;
use App\Notifications\CrisisEscalationNotification;
use App\Notifications\HelloNotification;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Notification;
use Tests\TestCase;

class EmailDesignTest extends TestCase
{
    use RefreshDatabase;

    public function test_every_email_uses_the_akilil_design(): void
    {
        foreach (glob(app_path('Notifications/*Notification.php')) as $file) {
            $this->assertStringNotContainsString('new MailMessage', file_get_contents($file), basename($file));
        }
        foreach (['dawn', 'day', 'dusk', 'night'] as $light) {
            $this->assertFileExists(public_path("brand/email-header-{$light}.jpg"));
        }
    }

    public function test_what_people_write_cannot_become_html(): void
    {
        $user = User::factory()->create(['name' => '<b>Eve</b>']);
        $html = (string) (new AdminMessageNotification('Hi <i>', "One <script>\nTwo"))->toMail($user)->render();

        $this->assertStringNotContainsString('<script>', $html);
        $this->assertStringNotContainsString('<b>Eve', $html);
        $this->assertMatchesRegularExpression('/One &lt;script&gt;<br \/>\s*Two/', $html);
    }

    public function test_a_call_for_help_is_plain_and_complete(): void
    {
        $person = User::factory()->create(['name' => 'Hana', 'phone' => '+251911000000']);
        $flag = (new CrisisFlag)->forceFill(['user_id' => $person->id, 'kind' => 'help_request', 'contact_method' => 'call', 'severity' => 1]);
        $html = (string) (new CrisisEscalationNotification($flag))->toMail(User::factory()->create())->render();

        foreach (['Contact Hana now', '+251911000000', $person->email, 'a phone call', '/admin/crisis-flags'] as $needed) {
            $this->assertStringContainsString($needed, $html);
        }
        $this->assertStringNotContainsString('email-header', $html);
    }

    public function test_the_hello_reaches_an_address_without_an_account(): void
    {
        config(['mail.default' => 'brevo', 'services.brevo.key' => 'k', 'mail.from' => ['address' => 'hello@akilil.app', 'name' => 'Akilil']]);
        Http::fake(['api.brevo.com/*' => Http::response(['messageId' => '1'], 201)]);
        Notification::route('mail', 'me@example.org')->notifyNow(new HelloNotification);
        Http::assertSent(fn ($r) => str_contains($r['htmlContent'], 'email-header-day') && str_contains($r['textContent'], 'Hello from Akilil')
            && ! str_contains($r['textContent'], '<'));
    }
}
