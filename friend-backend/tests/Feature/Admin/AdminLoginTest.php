<?php

namespace Tests\Feature\Admin;

use App\Filament\Pages\Auth\Login;
use App\Services\TwoFactorService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Livewire\Livewire;
use Tests\Support\SeedsAdminWorld;
use Tests\TestCase;

class AdminLoginTest extends TestCase
{
    use RefreshDatabase, SeedsAdminWorld;

    public function test_a_password_alone_does_not_open_the_panel_for_2fa_staff(): void
    {
        $admin = $this->staff('admin');
        $admin->forceFill(['password' => 'Pass-word-9'])->save();

        Livewire::test(Login::class)
            ->set('data.email', $admin->email)
            ->set('data.password', 'Pass-word-9')
            ->call('authenticate')
            ->assertHasErrors(['data.code']);
        $this->assertGuest();

        Livewire::test(Login::class)
            ->set('data.email', $admin->email)
            ->set('data.password', 'Pass-word-9')
            ->set('data.code', '000000')
            ->call('authenticate')
            ->assertHasErrors(['data.code']);
        $this->assertGuest();
    }

    public function test_the_right_code_signs_in(): void
    {
        $admin = $this->staff('admin');
        $admin->forceFill(['password' => 'Pass-word-9'])->save();
        $code = app(TwoFactorService::class)->currentCode($admin->totp_secret);

        Livewire::test(Login::class)
            ->set('data.email', $admin->email)
            ->set('data.password', 'Pass-word-9')
            ->set('data.code', $code)
            ->call('authenticate')
            ->assertHasNoErrors();
        $this->assertAuthenticatedAs($admin);
    }

    public function test_a_recovery_code_works_once(): void
    {
        $admin = $this->staff('admin');
        $admin->forceFill(['password' => 'Pass-word-9', 'totp_recovery_codes' => [Hash::make('ABCD-1234')]])->save();

        Livewire::test(Login::class)
            ->set('data.email', $admin->email)->set('data.password', 'Pass-word-9')->set('data.code', 'abcd-1234')
            ->call('authenticate')->assertHasNoErrors();
        $this->assertSame([], $admin->fresh()->totp_recovery_codes);
    }

    public function test_a_wrong_password_gives_the_generic_error(): void
    {
        $admin = $this->staff('admin');

        Livewire::test(Login::class)
            ->set('data.email', $admin->email)->set('data.password', 'nope')
            ->call('authenticate')->assertHasErrors(['data.email']);
        $this->assertGuest();
    }
}
