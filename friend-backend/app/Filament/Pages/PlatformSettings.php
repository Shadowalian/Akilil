<?php

namespace App\Filament\Pages;

use App\Filament\Concerns\StaffAccess;
use App\Models\PlatformSetting;
use Filament\Forms;
use Filament\Forms\Concerns\InteractsWithForms;
use Filament\Forms\Contracts\HasForms;
use Filament\Forms\Form;
use Filament\Notifications\Notification;
use Filament\Pages\Page;
use Illuminate\Support\Facades\Auth;

/** Fees, age limits and switches the team can change without a deploy. */
class PlatformSettings extends Page implements HasForms
{
    use InteractsWithForms, StaffAccess;

    protected static ?string $navigationIcon = 'heroicon-o-adjustments-horizontal';
    protected static ?string $navigationGroup = 'Platform';
    protected static ?string $navigationLabel = 'Settings';
    protected static ?string $title = 'Platform settings';
    protected static ?string $slug = 'platform-settings';
    protected static ?int $navigationSort = 10;
    protected static string $view = 'filament.pages.platform-settings';

    public ?array $data = [];

    public static function canAccess(): bool
    {
        return static::isAdmin();
    }

    /** Form field name ⇄ config key. Dots are not allowed in field names. */
    private static function fields(): array
    {
        return collect(PlatformSetting::EDITABLE)->keys()
            ->mapWithKeys(fn ($key) => [str_replace('.', '__', $key) => $key])->all();
    }

    public function mount(): void
    {
        $this->form->fill(collect(self::fields())->map(fn ($key) => config($key))->all());
    }

    public function form(Form $form): Form
    {
        $f = fn (string $key) => str_replace('.', '__', $key);
        $percent = fn (string $key, string $label, int $max) => Forms\Components\TextInput::make($f($key))
            ->label($label)->numeric()->minValue(0)->maxValue($max)->suffix('%')->required();

        // Stored in cents, edited in whole currency units.
        $etb = fn (string $key, string $label) => Forms\Components\TextInput::make($f($key))
            ->label($label)->numeric()->minValue(0)->required()->suffix(config('akilil.currency'))
            ->formatStateUsing(fn ($state) => $state !== null ? (int) $state / 100 : null)
            ->dehydrateStateUsing(fn ($state) => (int) round(((float) $state) * 100));

        return $form->statePath('data')->schema([
            Forms\Components\Section::make('Akilil fee')
                ->description('The share Akilil keeps from each payment. Changes apply to payments made from now on.')
                ->columns(3)
                ->schema([
                    $percent('akilil.fees.session_percent', 'Sessions', 60),
                    $percent('akilil.fees.group_percent', 'Group seats', 60),
                    $percent('akilil.fees.gift_percent', 'Live gifts', 80),
                ]),
            Forms\Components\Section::make('Price ceiling')
                ->description('The most a professional can charge. Existing prices above it stay until they next edit them.')
                ->columns(2)
                ->schema([
                    $etb('akilil.pricing.max_session_cents', 'Per session (individual, couples, family)'),
                    $etb('akilil.pricing.max_group_seat_cents', 'Per group seat'),
                ]),
            Forms\Components\Section::make('Visa and Mastercard from abroad')
                ->description('Cards are charged in US dollars and the wallet is filled in birr at this rate. Clients see the option once a rate is set and Chapa has switched on dollar payments for Akilil. Enter 0 to turn it off.')
                ->schema([$etb('akilil.cards.birr_cents_per_usd', 'Birr for 1 US dollar')->maxValue(100000)]),
            Forms\Components\Section::make('Ages and timing')
                ->columns(2)
                ->schema([
                    Forms\Components\TextInput::make($f('akilil.live.viewer_min_age'))->label('Minimum age to watch live')
                        ->numeric()->minValue(13)->maxValue(21)->suffix('years')->required(),
                    Forms\Components\TextInput::make($f('akilil.gifts.min_age'))->label('Minimum age to send gifts')
                        ->numeric()->minValue(13)->maxValue(21)->suffix('years')->required(),
                    Forms\Components\TextInput::make($f('akilil.teen_login_min_age'))->label('Youngest teen with their own sign-in')
                        ->numeric()->minValue(10)->maxValue(17)->suffix('years')->required(),
                    Forms\Components\TextInput::make($f('akilil.cooking.min_lead_hours'))->label('Cooking sessions: book at least')
                        ->numeric()->minValue(0)->maxValue(168)->suffix('hours ahead')->required()
                        ->helperText('So people have time to shop for the ingredients.'),
                ]),
            Forms\Components\Section::make('Sign-ups')
                ->columns(2)
                ->schema([
                    Forms\Components\Toggle::make($f('akilil.registrations_open'))->label('New clients can sign up'),
                    Forms\Components\Toggle::make($f('akilil.professional_signups_open'))->label('Professionals can apply'),
                ]),
            Forms\Components\Section::make('Notice in the apps')
                ->description('A short message shown at the top of both apps, for example before planned maintenance.')
                ->schema([
                    Forms\Components\Toggle::make($f('akilil.notice.enabled'))->label('Show the notice')->live(),
                    Forms\Components\Textarea::make($f('akilil.notice.text'))->label('Message')->rows(2)->maxLength(280)
                        ->required(fn (Forms\Get $get) => (bool) $get($f('akilil.notice.enabled'))),
                ]),
        ]);
    }

    public function save(): void
    {
        $state = $this->form->getState();
        foreach (self::fields() as $field => $key) {
            if (array_key_exists($field, $state)) {
                PlatformSetting::put($key, $state[$field] ?? '', Auth::id());
            }
        }
        Notification::make()->title('Settings saved')->success()->send();
    }
}
