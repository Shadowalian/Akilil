<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\TransactionResource\Pages;
use App\Filament\Support\Money;
use App\Models\Transaction;
use App\Services\AdminOperations;
use Filament\Forms;
use Filament\Infolists;
use Filament\Infolists\Infolist;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;

/**
 * The wallet ledger. Rows are never edited; corrections are new rows
 * (refunds and adjustments) so the history always adds up.
 */
class TransactionResource extends Resource
{
    use StaffAccess;

    protected static ?string $model = Transaction::class;
    protected static ?string $navigationIcon = 'heroicon-o-arrows-right-left';
    protected static ?string $navigationGroup = 'Finance';
    protected static ?string $navigationLabel = 'Transactions';
    protected static ?int $navigationSort = 20;
    protected static array $staffRoles = ['admin'];

    public const TYPES = [
        'payment' => 'Payment', 'gift' => 'Gift', 'topup' => 'Top-up', 'refund' => 'Refund',
        'payout' => 'Payout', 'subscription' => 'Subscription', 'adjustment' => 'Adjustment',
    ];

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
            Infolists\Components\Section::make('Transaction')
                ->columns(3)
                ->schema([
                    Infolists\Components\TextEntry::make('id')->label('#'),
                    Infolists\Components\TextEntry::make('user.name')->label('Account'),
                    Infolists\Components\TextEntry::make('user.email')->label('Email')->copyable(),
                    Infolists\Components\TextEntry::make('type')->badge()->formatStateUsing(fn ($state) => self::TYPES[$state] ?? $state),
                    Infolists\Components\TextEntry::make('status')->badge()->color(fn ($state) => self::statusColor($state)),
                    Infolists\Components\TextEntry::make('amount_cents')->label('Amount')
                        ->formatStateUsing(fn ($state, Transaction $r) => Money::format($state, $r->currency)),
                    Infolists\Components\TextEntry::make('gateway')->placeholder('Wallet'),
                    Infolists\Components\TextEntry::make('gateway_reference')->label('Gateway reference')->placeholder('—')->copyable(),
                    Infolists\Components\TextEntry::make('reference_type')->label('For')
                        ->formatStateUsing(fn ($state, Transaction $r) => $state ? class_basename($state).' #'.$r->reference_id : '—'),
                    Infolists\Components\TextEntry::make('created_at')->dateTime(),
                    Infolists\Components\TextEntry::make('processed_at')->dateTime()->placeholder('—'),
                    Infolists\Components\TextEntry::make('failure_reason')->label('Note')->placeholder('—'),
                ]),
        ]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->defaultSort('created_at', 'desc')
            ->modifyQueryUsing(fn (Builder $query) => $query->with('user'))
            ->columns([
                Tables\Columns\TextColumn::make('id')->label('#')->sortable(),
                Tables\Columns\TextColumn::make('created_at')->label('When')->dateTime('M j, Y · H:i')->sortable(),
                Tables\Columns\TextColumn::make('user.name')->label('Account')->searchable(),
                Tables\Columns\TextColumn::make('type')->badge()
                    ->formatStateUsing(fn ($state) => self::TYPES[$state] ?? $state)
                    ->color(fn (string $state) => match ($state) {
                        'payment', 'gift' => 'primary',
                        'topup'           => 'success',
                        'refund'          => 'warning',
                        'payout'          => 'info',
                        default           => 'gray',
                    }),
                Tables\Columns\TextColumn::make('status')->badge()->color(fn ($state) => self::statusColor($state)),
                Tables\Columns\TextColumn::make('amount_cents')->label('Amount')->alignRight()->sortable()
                    ->formatStateUsing(fn ($state, Transaction $r) => Money::format($state, $r->currency)),
                Tables\Columns\TextColumn::make('gateway')->placeholder('Wallet')->toggleable(),
                Tables\Columns\TextColumn::make('failure_reason')->label('Note')->limit(30)->placeholder('—')->toggleable(isToggledHiddenByDefault: true),
            ])
            ->filters([
                Tables\Filters\SelectFilter::make('type')->options(self::TYPES),
                Tables\Filters\SelectFilter::make('status')->options([
                    'pending' => 'Pending', 'succeeded' => 'Succeeded', 'failed' => 'Failed', 'refunded' => 'Refunded',
                ]),
                Tables\Filters\Filter::make('created_at')
                    ->form([
                        Forms\Components\DatePicker::make('from'),
                        Forms\Components\DatePicker::make('to'),
                    ])
                    ->query(fn ($query, array $data) => $query
                        ->when($data['from'] ?? null, fn ($q, $d) => $q->whereDate('created_at', '>=', $d))
                        ->when($data['to'] ?? null, fn ($q, $d) => $q->whereDate('created_at', '<=', $d))),
            ])
            ->headerActions([
                Tables\Actions\Action::make('export_csv')
                    ->label('Export CSV')
                    ->icon('heroicon-o-arrow-down-tray')
                    ->color('gray')
                    ->action(function (\Filament\Tables\Contracts\HasTable $livewire) {
                        $query = $livewire->getFilteredTableQuery()->reorder('id');

                        return response()->streamDownload(function () use ($query) {
                            $out = fopen('php://output', 'w');
                            fputcsv($out, ['id', 'created_at', 'user_id', 'type', 'status', 'amount', 'currency', 'gateway', 'gateway_reference', 'note']);
                            $query->chunk(1000, function ($rows) use ($out) {
                                foreach ($rows as $r) {
                                    fputcsv($out, [$r->id, $r->created_at, $r->user_id, $r->type, $r->status,
                                        number_format($r->amount_cents / 100, 2, '.', ''), $r->currency, $r->gateway, $r->gateway_reference, $r->failure_reason]);
                                }
                            });
                            fclose($out);
                        }, 'akilil-transactions-'.now()->format('Y-m-d').'.csv', ['Content-Type' => 'text/csv']);
                    }),
            ])
            ->actions([
                Tables\Actions\ViewAction::make(),
                Tables\Actions\Action::make('refund')
                    ->icon('heroicon-o-arrow-uturn-left')
                    ->color('warning')
                    ->visible(fn (Transaction $r) => $r->status === 'succeeded' && in_array($r->type, ['payment', 'gift', 'topup', 'subscription'], true))
                    ->modalDescription(fn (Transaction $r) => $r->type === 'topup'
                        ? 'The top-up is returned to the card through the payment provider and taken out of the wallet.'
                        : 'The amount goes back into the client\'s Akilil wallet and the professional\'s earning for it is reversed.')
                    ->form([Forms\Components\TextInput::make('reason')->required()->maxLength(255)])
                    ->action(fn (Transaction $record, array $data) => Money::attempt(
                        fn () => app(AdminOperations::class)->refundTransaction($record, $data['reason']),
                        'Refunded')),
            ]);
    }

    public static function statusColor(?string $state): string
    {
        return match ($state) {
            'succeeded' => 'success',
            'pending', 'processing' => 'warning',
            'failed'    => 'danger',
            'refunded'  => 'info',
            default     => 'gray',
        };
    }

    public static function getPages(): array
    {
        return [
            'index' => Pages\ListTransactions::route('/'),
            'view'  => Pages\ViewTransaction::route('/{record}'),
        ];
    }
}
