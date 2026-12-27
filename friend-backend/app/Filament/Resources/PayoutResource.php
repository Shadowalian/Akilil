<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\PayoutResource\Pages;
use App\Filament\Support\Money;
use App\Models\Payout;
use App\Services\AdminOperations;
use App\Services\EarningsService;
use Filament\Forms;
use Filament\Infolists;
use Filament\Infolists\Infolist;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;

/**
 * Withdrawal requests from professionals. Flow: scheduled → processing →
 * succeeded, or failed (which returns the money to their available balance).
 */
class PayoutResource extends Resource
{
    use StaffAccess;

    protected static ?string $model = Payout::class;
    protected static ?string $navigationIcon = 'heroicon-o-banknotes';
    protected static ?string $navigationGroup = 'Finance';
    protected static ?int $navigationSort = 10;
    protected static array $staffRoles = ['admin'];

    public const LABELS = ['scheduled' => 'Waiting', 'processing' => 'Processing', 'succeeded' => 'Sent', 'failed' => 'Failed'];

    public static function getNavigationBadge(): ?string
    {
        $n = Payout::whereIn('status', ['scheduled', 'processing'])->count();

        return $n > 0 ? (string) $n : null;
    }

    public static function getNavigationBadgeColor(): ?string
    {
        return 'warning';
    }

    public static function canCreate(): bool
    {
        return false;
    }

    public static function canEdit($record): bool
    {
        return false;
    }

    public static function infolist(Infolist $infolist): Infolist
    {
        return $infolist->schema([
            Infolists\Components\Section::make('Payout')
                ->columns(3)
                ->schema([
                    Infolists\Components\TextEntry::make('professional.name')->label('Professional'),
                    Infolists\Components\TextEntry::make('professional.email')->label('Email')->copyable(),
                    Infolists\Components\TextEntry::make('professional.phone')->label('Phone')->placeholder('—'),
                    Infolists\Components\TextEntry::make('amount_cents')->label('Amount')
                        ->formatStateUsing(fn ($state, Payout $r) => Money::format($state, $r->currency)),
                    Infolists\Components\TextEntry::make('status')->badge()->color(fn ($state) => self::statusColor($state))
                        ->formatStateUsing(fn ($state) => self::LABELS[$state] ?? $state),
                    Infolists\Components\TextEntry::make('created_at')->label('Requested')->dateTime(),
                    Infolists\Components\TextEntry::make('destination')->label('Sent to')->placeholder('—'),
                    Infolists\Components\TextEntry::make('gateway')->label('Sent via')->placeholder('—'),
                    Infolists\Components\TextEntry::make('gateway_payout_id')->label('Reference')->placeholder('—')->copyable(),
                    Infolists\Components\TextEntry::make('processed_at')->dateTime()->placeholder('—'),
                    Infolists\Components\TextEntry::make('failure_reason')->label('Why it failed')->placeholder('—')->columnSpanFull(),
                ]),
            Infolists\Components\Section::make('Balance check')
                ->description('What this professional has earned, net of fees, and not yet withdrawn.')
                ->schema([
                    Infolists\Components\TextEntry::make('available')
                        ->label('Available now')
                        ->state(fn (Payout $r) => $r->professional
                            ? Money::format(app(EarningsService::class)->availableCents($r->professional), $r->currency)
                            : '—'),
                ]),
        ]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->defaultSort('created_at', 'desc')
            ->modifyQueryUsing(fn (Builder $query) => $query->with('professional'))
            ->columns([
                Tables\Columns\TextColumn::make('id')->label('#')->sortable(),
                Tables\Columns\TextColumn::make('created_at')->label('Requested')->since()->sortable(),
                Tables\Columns\TextColumn::make('professional.name')->label('Professional')->searchable(),
                Tables\Columns\TextColumn::make('amount_cents')->label('Amount')->alignRight()->sortable()
                    ->formatStateUsing(fn ($state, Payout $r) => Money::format($state, $r->currency)),
                Tables\Columns\TextColumn::make('status')->badge()->color(fn ($state) => self::statusColor($state))
                    ->formatStateUsing(fn ($state) => self::LABELS[$state] ?? $state),
                Tables\Columns\TextColumn::make('gateway_payout_id')->label('Reference')->placeholder('—')->toggleable(),
            ])
            ->filters([
                Tables\Filters\SelectFilter::make('status')->options([
                    'scheduled' => 'Waiting', 'processing' => 'Processing', 'succeeded' => 'Sent', 'failed' => 'Failed',
                ]),
            ])
            ->actions([
                Tables\Actions\ViewAction::make(),
                Tables\Actions\Action::make('start')
                    ->label('Start')
                    ->icon('heroicon-o-play')
                    ->color('info')
                    ->visible(fn (Payout $r) => $r->status === 'scheduled')
                    ->requiresConfirmation()
                    ->modalDescription('Mark this payout as being processed so nobody sends it twice.')
                    ->action(fn (Payout $record) => Money::attempt(
                        fn () => app(AdminOperations::class)->startPayout($record), 'Marked as processing')),
                Tables\Actions\Action::make('complete')
                    ->label('Mark sent')
                    ->icon('heroicon-o-check-circle')
                    ->color('success')
                    ->visible(fn (Payout $r) => in_array($r->status, ['scheduled', 'processing'], true))
                    ->form([
                        Forms\Components\Select::make('method')->label('Sent via')->required()
                            ->options(['bank' => 'Bank transfer', 'telebirr' => 'Telebirr', 'chapa' => 'Chapa', 'other' => 'Other']),
                        Forms\Components\TextInput::make('reference')->label('Transfer reference')->required()->maxLength(191),
                    ])
                    ->action(fn (Payout $record, array $data) => Money::attempt(
                        fn () => app(AdminOperations::class)->completePayout($record, $data['reference'], $data['method']),
                        'Payout marked as sent')),
                Tables\Actions\Action::make('fail')
                    ->label('Mark failed')
                    ->icon('heroicon-o-x-circle')
                    ->color('danger')
                    ->visible(fn (Payout $r) => in_array($r->status, ['scheduled', 'processing'], true))
                    ->form([Forms\Components\Textarea::make('reason')->label('Reason (sent to the professional)')->required()->maxLength(500)])
                    ->action(fn (Payout $record, array $data) => Money::attempt(
                        fn () => app(AdminOperations::class)->failPayout($record, $data['reason']),
                        'Payout marked as failed; the money is available to them again')),
            ]);
    }

    public static function statusColor(?string $state): string
    {
        return match ($state) {
            'scheduled'  => 'warning',
            'processing' => 'info',
            'succeeded'  => 'success',
            'failed'     => 'danger',
            default      => 'gray',
        };
    }

    public static function getPages(): array
    {
        return [
            'index' => Pages\ListPayouts::route('/'),
            'view'  => Pages\ViewPayout::route('/{record}'),
        ];
    }
}
