<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\EarningResource\Pages;
use App\Filament\Support\Money;
use App\Models\Earning;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;

/** What each paid session, seat and gift was worth to the professional, and Akilil's fee. */
class EarningResource extends Resource
{
    use StaffAccess;

    protected static ?string $model = Earning::class;
    protected static ?string $navigationIcon = 'heroicon-o-chart-bar';
    protected static ?string $navigationGroup = 'Finance';
    protected static ?string $navigationLabel = 'Earnings & fees';
    protected static ?int $navigationSort = 30;
    protected static array $staffRoles = ['admin'];

    public static function canCreate(): bool
    {
        return false;
    }

    public static function canEdit($record): bool
    {
        return false;
    }

    public static function table(Table $table): Table
    {
        return $table
            ->defaultSort('created_at', 'desc')
            ->modifyQueryUsing(fn (Builder $query) => $query->with('professional'))
            ->columns([
                Tables\Columns\TextColumn::make('created_at')->label('When')->date()->sortable(),
                Tables\Columns\TextColumn::make('professional.name')->label('Professional')->searchable(),
                Tables\Columns\TextColumn::make('kind')->badge()->formatStateUsing(fn ($state) => match ($state) {
                    'session' => 'Session', 'group_seat' => 'Group seat', 'gift' => 'Gift', default => $state,
                }),
                Tables\Columns\TextColumn::make('gross_cents')->label('Paid')->alignRight()
                    ->formatStateUsing(fn ($state, Earning $record) => Money::format($state, $record->currency))
                    ->summarize(Tables\Columns\Summarizers\Sum::make()->formatStateUsing(fn ($state) => Money::format($state))),
                Tables\Columns\TextColumn::make('fee_cents')->label('Akilil fee')->alignRight()
                    ->formatStateUsing(fn ($state, Earning $record) => Money::format($state, $record->currency))
                    ->summarize(Tables\Columns\Summarizers\Sum::make()->formatStateUsing(fn ($state) => Money::format($state))),
                Tables\Columns\TextColumn::make('net_cents')->label('To professional')->alignRight()
                    ->formatStateUsing(fn ($state, Earning $record) => Money::format($state, $record->currency))
                    ->summarize(Tables\Columns\Summarizers\Sum::make()->formatStateUsing(fn ($state) => Money::format($state))),
                Tables\Columns\TextColumn::make('status')->badge()->color(fn ($state) => $state === 'available' ? 'success' : 'danger'),
            ])
            ->filters([
                Tables\Filters\SelectFilter::make('kind')->options(['session' => 'Session', 'group_seat' => 'Group seat', 'gift' => 'Gift']),
                Tables\Filters\SelectFilter::make('status')->options(['available' => 'Counted', 'reversed' => 'Reversed']),
            ]);
    }

    public static function getPages(): array
    {
        return ['index' => Pages\ListEarnings::route('/')];
    }
}
