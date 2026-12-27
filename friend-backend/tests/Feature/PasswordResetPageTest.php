<?php

namespace Tests\Feature;

use App\Models\User;
use App\Notifications\PasswordResetCodeNotification;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Notification;
use Tests\TestCase;

class PasswordResetPageTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        Notification::fake();
        $this->user = User::factory()->create(['name' => 'Hana Bekele', 'email' => 'hana@example.com', 'role' => 'user']);
    }

    private function ask(array $headers = []): PasswordResetCodeNotification
    {
        $this->postJson('/api/auth/forgot-password', ['email' => 'hana@example.com'], $headers)->assertOk();

        return Notification::sent($this->user, PasswordResetCodeNotification::class)->last();
    }

    private function token(PasswordResetCodeNotification $n): string
    {
        parse_str(parse_url($n->url, PHP_URL_QUERY), $q);

        return $q['t'];
    }

    public function test_the_email_has_the_button_and_the_code(): void
    {
        $n = $this->ask();
        $mail = $n->toMail($this->user);
        $html = (string) $mail->render();

        $this->assertStringContainsString('href="'.e($n->url).'"', $html);
        $this->assertStringContainsString($n->code, $html);
        $this->assertStringContainsString('Hello Hana,', $html);
    }

    public function test_the_button_changes_the_password_once(): void
    {
        $this->user->createToken('old-phone');
        $n = $this->ask();
        $t = $this->token($n);

        // Mail scanners open the link first; it must still work after.
        $this->get($n->url)->assertOk()->assertSee('hana@example.com')->assertHeader('Referrer-Policy', 'no-referrer');
        $this->get($n->url)->assertOk()->assertSee('Save my new password');
        $this->post('/reset-password', ['t' => $t, 'password' => 'weak'])->assertStatus(422)->assertSee('not strong enough');
        $this->post('/reset-password', ['t' => $t, 'password' => 'New-pass-9'])->assertOk()->assertSee('Your password is changed');

        $this->assertSame(0, $this->user->tokens()->count());
        $this->postJson('/api/auth/login', ['email' => 'hana@example.com', 'password' => 'New-pass-9'])->assertOk();
        $this->post('/reset-password', ['t' => $t, 'password' => 'Other-pass-9'])->assertStatus(422)->assertSee('run out');
        // The code from the same email is spent too.
        $this->postJson('/api/auth/reset-password', ['email' => 'hana@example.com', 'token' => $n->code, 'password' => 'Other-pass-9', 'password_confirmation' => 'Other-pass-9'])->assertStatus(422);
    }

    public function test_asking_again_or_waiting_ends_the_old_link(): void
    {
        $old = $this->ask();
        $new = $this->ask();
        $this->get($old->url)->assertSee('run out');
        $this->get($new->url)->assertSee('Save my new password');

        $this->travel(16)->minutes();
        $this->get($new->url)->assertSee('run out');
        $this->get('/reset-password')->assertOk()->assertSee('run out');
    }

    public function test_using_the_code_ends_the_link(): void
    {
        $n = $this->ask();
        $this->postJson('/api/auth/reset-password', ['email' => 'hana@example.com', 'token' => $n->code, 'password' => 'New-pass-9', 'password_confirmation' => 'New-pass-9'])->assertOk();
        $this->get($n->url)->assertSee('run out');
    }

    public function test_a_new_link_can_be_sent_from_the_page_without_revealing_accounts(): void
    {
        $known = $this->post('/reset-password/new', ['email' => 'hana@example.com'])->assertOk()->getContent();
        $unknown = $this->post('/reset-password/new', ['email' => 'nobody@example.com'])->assertOk()->getContent();
        // Livewire may add its own tags to one of the pages; only what is read counts.
        $words = fn (string $html) => trim(preg_replace('/\s+/', ' ', strip_tags(preg_replace('#<(style|script)\b.*?</\1>#s', '', $html))));
        $this->assertNotSame('', $words($known));
        $this->assertSame($words($known), $words($unknown));
        Notification::assertSentToTimes($this->user, PasswordResetCodeNotification::class, 1);
    }

    public function test_amharic_app_gets_an_amharic_email_and_page(): void
    {
        $n = $this->ask(['Accept-Language' => 'am']);
        $this->assertSame('am', $n->locale);
        $this->get($n->url)->assertSee('አዲስ የይለፍ ቃል ይምረጡ');
    }
}
