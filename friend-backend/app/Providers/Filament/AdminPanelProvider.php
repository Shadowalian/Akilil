<?php

namespace App\Providers\Filament;

use App\Models\User;
use App\Filament\Pages\TwoFactorSetup;
use Filament\Enums\ThemeMode;
use Filament\Http\Middleware\Authenticate;
use Filament\Http\Middleware\DisableBladeIconComponents;
use Filament\Http\Middleware\DispatchServingFilamentEvent;
use Filament\Navigation\MenuItem;
use Filament\Panel;
use Filament\PanelProvider;
use Filament\Support\Colors\Color;
use Filament\View\PanelsRenderHook;
use Filament\Widgets;
use Illuminate\Cookie\Middleware\AddQueuedCookiesToResponse;
use Illuminate\Cookie\Middleware\EncryptCookies;
use Illuminate\Foundation\Http\Middleware\VerifyCsrfToken;
use Illuminate\Routing\Middleware\SubstituteBindings;
use Illuminate\Session\Middleware\AuthenticateSession;
use Illuminate\Session\Middleware\StartSession;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\HtmlString;
use Illuminate\View\Middleware\ShareErrorsFromSession;

/**
 * Filament admin panel for Akilil, themed with the same tokens as the apps.
 */
class AdminPanelProvider extends PanelProvider
{
    public function panel(Panel $panel): Panel
    {
        return $panel
            ->default()
            ->id('admin')
            ->path('admin')
            ->brandName('Akilil Admin')
            ->brandLogo(fn () => view('filament.brand'))
            ->brandLogoHeight('28px')
            ->favicon(asset('brand/akilil-mark.svg'))
            ->login(\App\Filament\Pages\Auth\Login::class)
            ->passwordReset()
            ->profile(\App\Filament\Pages\Auth\EditProfile::class, isSimple: false)
            ->darkMode(false)
            ->defaultThemeMode(ThemeMode::Light)
            ->font('Geist', provider: \Filament\FontProviders\LocalFontProvider::class)
            ->sidebarCollapsibleOnDesktop()
            ->maxContentWidth(\Filament\Support\Enums\MaxWidth::SevenExtraLarge)
            ->globalSearchKeyBindings(['command+k', 'ctrl+k'])
            ->colors([
                // Same palette as the apps (packages/core design_tokens.dart).
                'primary' => [
                    50 => '255, 247, 237', 100 => '255, 237, 213', 200 => '254, 215, 170', 300 => '253, 186, 116',
                    400 => '251, 146, 60', 500 => '249, 115, 22', 600 => '204, 74, 10', 700 => '168, 60, 8',
                    800 => '138, 49, 8', 900 => '107, 35, 4', 950 => '67, 20, 7',
                ],
                'info' => [
                    50 => '236, 254, 255', 100 => '217, 246, 249', 200 => '165, 236, 243', 300 => '103, 221, 233',
                    400 => '34, 199, 216', 500 => '14, 165, 183', 600 => '14, 124, 140', 700 => '14, 99, 112',
                    800 => '17, 80, 91', 900 => '19, 67, 77', 950 => '8, 43, 51',
                ],
                'success' => Color::Green,
                'warning' => Color::Amber,
                'danger'  => Color::Red,
                'gray'    => Color::Stone,
            ])
            ->renderHook(
                PanelsRenderHook::HEAD_END,
                fn (): HtmlString => new HtmlString(
                    '<link rel="stylesheet" href="'.asset('css/akilil-admin.css').'?v='.@filemtime(public_path('css/akilil-admin.css')).'">'
                ),
            )
            ->discoverResources(in: app_path('Filament/Resources'), for: 'App\\Filament\\Resources')
            ->discoverPages(in: app_path('Filament/Pages'), for: 'App\\Filament\\Pages')
            ->pages([
                \App\Filament\Pages\Dashboard::class,
                TwoFactorSetup::class,
                \App\Filament\Pages\PlatformSettings::class,
                \App\Filament\Pages\Broadcast::class,
            ])
            ->discoverWidgets(in: app_path('Filament/Widgets'), for: 'App\\Filament\\Widgets')
            ->widgets([
                \App\Filament\Widgets\NeedsAttention::class,
                \App\Filament\Widgets\StatsOverview::class,
                \App\Filament\Widgets\SessionsChart::class,
                \App\Filament\Widgets\RevenueChart::class,
            ])
            ->navigationGroups([
                'Safety',
                'Care',
                'People',
                'Community',
                'Live',
                'Finance',
                'Catalog',
                'Platform',
            ])
            ->userMenuItems([
                'logout' => MenuItem::make()->label('Log out')->url(fn () => route('filament.admin.auth.logout')),
            ])
            ->middleware([
                EncryptCookies::class,
                AddQueuedCookiesToResponse::class,
                StartSession::class,
                AuthenticateSession::class,
                ShareErrorsFromSession::class,
                VerifyCsrfToken::class,
                SubstituteBindings::class,
                DisableBladeIconComponents::class,
                DispatchServingFilamentEvent::class,
            ])
            ->authMiddleware([
                Authenticate::class,
                // Staff must have TOTP on before they can open any admin page.
                \App\Http\Middleware\PanelEnsureTwoFactorEnabled::class,
            ]);
    }

    public static function canAccess(): bool
    {
        /** @var User|null $user */
        $user = Auth::user();
        return $user !== null && $user->hasAnyRole(['admin', 'support', 'moderator']);
    }
}
