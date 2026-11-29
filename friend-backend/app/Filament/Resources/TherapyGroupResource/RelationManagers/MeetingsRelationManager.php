<?php

namespace App\Filament\Resources\TherapyGroupResource\RelationManagers;

use App\Filament\Support\Money;
use App\Models\TherapyGroupMeeting;
use App\Services\AdminOperations;
use Filament\Forms;
use Filament\Resources\RelationManagers\RelationManager;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;

class MeetingsRelationManager extends RelationManager
{
    protected static string $relationship = 'meetings';
    protected static ?string $title = 'Meetings';

    public function isReadOnly(): bool
    {
        return false;
    }

    public function table(Table $table): Table
    {
        return $table
            ->defaultSort('scheduled_at', 'desc')
            ->modifyQueryUsing(fn (Builder $query) => $query->withCount('reservedSeats'))
            ->columns([
                Tables\Columns\TextColumn::make('scheduled_at')->label('When')->dateTime('M j, Y · g:i A'),
                Tables\Columns\TextColumn::make('title')->placeholder('—'),
                Tables\Columns\TextColumn::make('duration_minutes')->label('Length')->suffix(' min'),
                Tables\Columns\TextColumn::make('reserved_seats_count')->label('Seats taken'),
                Tables\Columns\TextColumn::make('price_cents')->label('Seat price')
                    ->formatStateUsing(fn ($state, TherapyGroupMeeting $record) => (int) $state > 0 ? Money::format($state, $record->currency) : 'Free'),
                Tables\Columns\TextColumn::make('status')->badge()->color(fn ($state) => match ($state) {
                    'scheduled' => 'warning', 'live' => 'danger', 'ended' => 'gray', 'cancelled' => 'gray', default => 'gray',
                }),
            ])
            ->actions([
                Tables\Actions\Action::make('cancel')
                    ->label('Cancel & refund')
                    ->icon('heroicon-o-x-circle')
                    ->color('danger')
                    ->visible(fn (TherapyGroupMeeting $record) => $record->status === 'scheduled')
                    ->modalDescription('Everyone with a seat is refunded to their wallet and told why.')
                    ->form([Forms\Components\Textarea::make('reason')->label('Reason (sent to everyone)')->required()->maxLength(500)])
                    ->action(fn (TherapyGroupMeeting $record, array $data) => Money::attempt(
                        fn () => app(AdminOperations::class)->cancelGroupMeeting($record, $data['reason']),
                        'Meeting cancelled; seats refunded')),
            ]);
    }
}
