<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\UserResource\Pages;
use App\Filament\Support\Money;
use App\Models\User;
use App\Notifications\AdminMessageNotification;
use App\Services\AdminOperations;
use Filament\Forms;
use Filament\Forms\Form;
use Filament\Infolists;
use Filament\Infolists\Infolist;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\SoftDeletingScope;

class UserResource extends Resource
{
    use StaffAccess;

    protected static ?string $model = User::class;
    protected static ?string $navigationIcon = 'heroicon-o-users';
    protected static ?string $navigationGroup = 'People';
    protected static ?string $navigationLabel = 'Accounts';
    protected static ?string $modelLabel = 'account';
    protected static ?int $navigationSort = 10;
    protected static ?string $recordTitleAttribute = 'name';
    protected static array $staffRoles = ['admin', 'support'];

    public static function getGloballySearchableAttributes(): array
    {
        return ['name', 'email', 'phone'];
    }

    public static function getEloquentQuery(): Builder
    {
        return parent::getEloquentQuery()->withoutGlobalScopes([SoftDeletingScope::class]);
    }

    public static function form(Form $form): Form
    {
        return $form->schema([
            Forms\Components\Section::make('Identity')
                ->columns(2)
                ->schema([
                    Forms\Components\TextInput::make('name')->required()->maxLength(191),
                    Forms\Components\TextInput::make('email')->email()->required()->maxLength(191)
                        ->unique(ignoreRecord: true),
                    Forms\Components\TextInput::make('phone')->tel()->maxLength(32),
                    Forms\Components\Select::make('locale')->options(['en' => 'English', 'am' => 'Amharic']),
                    Forms\Components\TextInput::make('timezone')->maxLength(64),
                    Forms\Components\DatePicker::make('date_of_birth')->disabled()
                        ->helperText('Set by the person at sign-up; it decides which care they can book.'),
                ]),
        ]);
    }

    public static function infolist(Infolist $infolist): Infolist
    {
        return $infolist->schema([
            Infolists\Components\Section::make()
                ->columns(4)
                ->schema([
                    Infolists\Components\TextEntry::make('name')->weight('bold'),
                    Infolists\Components\TextEntry::make('email')->copyable(),
                    Infolists\Components\TextEntry::make('phone')->placeholder('—')->copyable(),
                    Infolists\Components\TextEntry::make('account_type')->label('Type')->badge()
                        ->state(fn (User $r) => self::typeOf($r))
                        ->color(fn ($state) => self::typeColor($state)),
                    Infolists\Components\TextEntry::make('status')->badge()
                        ->state(fn (User $r) => $r->deleted_at ? 'Suspended' : 'Active')
                        ->color(fn ($state) => $state === 'Active' ? 'success' : 'danger'),
                    Infolists\Components\IconEntry::make('totp_enabled')->label('Two-step sign-in')->boolean(),
                    Infolists\Components\TextEntry::make('email_verified_at')->label('Email verified')->dateTime()->placeholder('Not yet'),
                    Infolists\Components\TextEntry::make('age')->label('Age')
                        ->state(fn (User $r) => $r->age() ?? '—'),
                    Infolists\Components\TextEntry::make('created_at')->label('Joined')->dateTime(),
                    Infolists\Components\TextEntry::make('last_seen_at')->label('Last seen')->since()->placeholder('Never'),
                    Infolists\Components\TextEntry::make('locale')->formatStateUsing(fn ($state) => $state === 'am' ? 'Amharic' : 'English'),
                    Infolists\Components\TextEntry::make('staff_roles')->label('Staff roles')
                        ->state(fn (User $r) => $r->getRoleNames()->implode(', ') ?: '—'),
                ]),
            Infolists\Components\Section::make('Activity')
                ->columns(4)
                ->schema([
                    Infolists\Components\TextEntry::make('wallet_balance')->label('Wallet')
                        ->state(fn (User $r) => Money::format(\App\Models\Wallet::where('user_id', $r->id)->value('balance_cents'))),
                    Infolists\Components\TextEntry::make('bookings')->label('Sessions booked')
                        ->state(fn (User $r) => $r->appointmentsAsClient()->count()),
                    Infolists\Components\TextEntry::make('hosted')->label('Sessions hosted')
                        ->state(fn (User $r) => $r->appointmentsAsProfessional()->count()),
                    Infolists\Components\TextEntry::make('dependents_count')->label('Family members')
                        ->state(fn (User $r) => $r->dependents()->count()),
                ]),
        ]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->defaultSort('created_at', 'desc')
            ->modifyQueryUsing(fn (Builder $query) => $query->with('roles'))
            ->columns([
                Tables\Columns\TextColumn::make('name')->searchable()->sortable()
                    ->description(fn (User $r) => $r->email),
                Tables\Columns\TextColumn::make('phone')->searchable()->placeholder('—')->toggleable(isToggledHiddenByDefault: true),
                Tables\Columns\TextColumn::make('account_type')->label('Type')->badge()
                    ->state(fn (User $r) => self::typeOf($r))
                    ->color(fn ($state) => self::typeColor($state)),
                Tables\Columns\TextColumn::make('status')->badge()
                    ->state(fn (User $r) => $r->deleted_at ? 'Suspended' : 'Active')
                    ->color(fn ($state) => $state === 'Active' ? 'success' : 'danger'),
                Tables\Columns\IconColumn::make('totp_enabled')->label('2FA')->boolean()
                    ->falseIcon('heroicon-o-minus')->falseColor('gray')->toggleable(),
                Tables\Columns\TextColumn::make('created_at')->label('Joined')->date()->sortable(),
                Tables\Columns\TextColumn::make('last_seen_at')->label('Last seen')->since()->sortable()->placeholder('Never'),
            ])
            ->filters([
                Tables\Filters\SelectFilter::make('role')->label('Type')
                    ->options(['user' => 'Client', 'professional' => 'Professional']),
                Tables\Filters\TernaryFilter::make('totp_enabled')->label('Two-step sign-in'),
                Tables\Filters\TernaryFilter::make('email_verified_at')->label('Email verified')->nullable(),
            ])
            ->actions([
                Tables\Actions\ViewAction::make(),
                Tables\Actions\ActionGroup::make(self::accountActions(Tables\Actions\Action::class)),
            ])
            ->bulkActions([
                // Until online payments go live, this is how testers get credit to book.
                Tables\Actions\BulkAction::make('credit_bulk')
                    ->label('Add wallet credit')
                    ->icon('heroicon-o-wallet')
                    ->visible(fn () => self::isAdmin())
                    ->form([
                        Forms\Components\TextInput::make('amount')->label('Amount each ('.config('akilil.currency').')')
                            ->numeric()->minValue(1)->required()->default(5000),
                        Forms\Components\TextInput::make('reason')->required()->default('Test credit')->maxLength(255),
                    ])
                    ->action(function ($records, array $data) {
                        $ops = app(AdminOperations::class);
                        $cents = (int) round(((float) $data['amount']) * 100);
                        $records->each(fn (User $u) => $ops->adjustWallet($u, $cents, $data['reason']));
                        \Filament\Notifications\Notification::make()
                            ->title('Credit added to '.$records->count().' accounts')->success()->send();
                    }),
                Tables\Actions\BulkAction::make('message_bulk')
                    ->label('Send a message')
                    ->icon('heroicon-o-envelope')
                    ->form(self::messageForm())
                    ->action(function ($records, array $data) {
                        $records->each(fn (User $u) => $u->notify(new AdminMessageNotification($data['subject'], $data['body'])));
                        \Filament\Notifications\Notification::make()->title('Message sent to '.$records->count())->success()->send();
                    }),
            ]);
    }

    /**
     * Account actions, built for either a table row or a page header
     * (Filament has a separate Action class for each).
     *
     * @param  class-string  $action
     */
    public static function accountActions(string $action): array
    {
        $ops = fn () => app(AdminOperations::class);

        return [
            $action::make('message')
                ->label('Send a message')
                ->icon('heroicon-o-envelope')
                ->form(self::messageForm())
                ->action(fn (User $record, array $data) => Money::attempt(
                    fn () => $record->notify(new AdminMessageNotification($data['subject'], $data['body'])), 'Message sent')),

            $action::make('adjust_wallet')
                ->label('Adjust wallet')
                ->icon('heroicon-o-wallet')
                ->visible(fn () => self::isAdmin())
                ->form([
                    Forms\Components\TextInput::make('amount')->label('Amount ('.config('akilil.currency').')')
                        ->numeric()->required()->helperText('Positive to add credit, negative to take it away.'),
                    Forms\Components\TextInput::make('reason')->required()->maxLength(255),
                ])
                ->action(fn (User $record, array $data) => Money::attempt(
                    fn () => $ops()->adjustWallet($record, (int) round(((float) $data['amount']) * 100), $data['reason']),
                    'Wallet adjusted')),

            $action::make('reset_2fa')
                ->label('Reset two-step sign-in')
                ->icon('heroicon-o-key')
                ->color('warning')
                ->visible(fn (User $record) => (bool) $record->totp_enabled)
                ->requiresConfirmation()
                ->modalDescription('Use this only after confirming who you are talking to. They will be signed out and asked to set two-step sign-in up again.')
                ->action(fn (User $record) => Money::attempt(fn () => $ops()->resetTwoFactor($record), 'Two-step sign-in reset')),

            $action::make('verify_email')
                ->label('Mark email verified')
                ->icon('heroicon-o-check-badge')
                ->visible(fn (User $record) => $record->email_verified_at === null)
                ->requiresConfirmation()
                ->action(fn (User $record) => Money::attempt(
                    fn () => $record->forceFill(['email_verified_at' => now()])->save(), 'Email marked verified')),

            $action::make('staff_roles')
                ->label('Staff roles')
                ->icon('heroicon-o-shield-check')
                ->visible(fn () => self::isAdmin())
                ->fillForm(fn (User $record) => ['roles' => $record->getRoleNames()->all()])
                ->form([
                    Forms\Components\CheckboxList::make('roles')
                        ->options([
                            'admin'     => 'Admin: everything, including money, settings and staff',
                            'support'   => 'Support: accounts, bookings, care and safety',
                            'moderator' => 'Moderator: community, live, reviews and recipes',
                        ]),
                ])
                ->action(fn (User $record, array $data) => Money::attempt(
                    fn () => $ops()->setStaffRoles($record, $data['roles'] ?? []), 'Staff roles saved')),

            $action::make('suspend')
                ->icon('heroicon-o-no-symbol')
                ->color('danger')
                ->visible(fn (User $record) => $record->deleted_at === null)
                ->modalDescription('They are signed out on every device and cannot sign in until reactivated. Professionals stop taking bookings.')
                ->form([Forms\Components\Textarea::make('reason')->label('Reason (kept in the audit log)')->required()->maxLength(500)])
                ->action(fn (User $record, array $data) => Money::attempt(fn () => $ops()->suspend($record, $data['reason']), 'Account suspended')),

            $action::make('reactivate')
                ->icon('heroicon-o-arrow-uturn-left')
                ->color('success')
                ->visible(fn (User $record) => $record->deleted_at !== null)
                ->requiresConfirmation()
                ->action(fn (User $record) => Money::attempt(fn () => $ops()->reactivate($record), 'Account reactivated')),
        ];
    }

    public static function messageForm(): array
    {
        return [
            Forms\Components\TextInput::make('subject')->required()->maxLength(120),
            Forms\Components\Textarea::make('body')->label('Message')->required()->rows(5)->maxLength(2000)
                ->helperText('Arrives in the app and by email.'),
        ];
    }

    public static function typeOf(User $r): string
    {
        if ($r->relationLoaded('roles') ? $r->roles->isNotEmpty() : $r->roles()->exists()) {
            return 'Staff';
        }

        return $r->role === 'professional' ? 'Professional' : 'Client';
    }

    public static function typeColor(string $type): string
    {
        return match ($type) {
            'Staff'        => 'primary',
            'Professional' => 'info',
            default        => 'gray',
        };
    }

    public static function getPages(): array
    {
        return [
            'index' => Pages\ListUsers::route('/'),
            'view'  => Pages\ViewUser::route('/{record}'),
            'edit'  => Pages\EditUser::route('/{record}/edit'),
        ];
    }
}
