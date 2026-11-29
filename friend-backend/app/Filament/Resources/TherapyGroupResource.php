<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\TherapyGroupResource\Pages;
use App\Filament\Resources\TherapyGroupResource\RelationManagers;
use App\Filament\Support\Money;
use App\Models\TherapyGroup;
use App\Notifications\AdminMessageNotification;
use Filament\Forms;
use Filament\Infolists;
use Filament\Infolists\Infolist;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;

/** Group therapy, faith circles and cooking classes hosted by professionals. */
class TherapyGroupResource extends Resource
{
    use StaffAccess;

    protected static ?string $model = TherapyGroup::class;
    protected static ?string $navigationIcon = 'heroicon-o-user-group';
    protected static ?string $navigationGroup = 'Care';
    protected static ?string $navigationLabel = 'Groups';
    protected static ?string $modelLabel = 'group';
    protected static ?int $navigationSort = 2;
    protected static array $staffRoles = ['admin', 'support'];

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
            Infolists\Components\Section::make()
                ->columns(4)
                ->schema([
                    Infolists\Components\TextEntry::make('title')->weight('bold')->columnSpan(2),
                    Infolists\Components\TextEntry::make('professional.name')->label('Host'),
                    Infolists\Components\TextEntry::make('category.name')->label('Pillar')->badge(),
                    Infolists\Components\TextEntry::make('status')->badge()
                        ->color(fn ($state) => $state === 'active' ? 'success' : 'gray'),
                    Infolists\Components\IconEntry::make('is_open')->label('Open to join')->boolean(),
                    Infolists\Components\TextEntry::make('members')->label('Members')
                        ->state(fn (TherapyGroup $r) => $r->activeMembers()->count().' / '.$r->max_members),
                    Infolists\Components\TextEntry::make('price_cents')->label('Per meeting')
                        ->formatStateUsing(fn ($state, TherapyGroup $r) => (int) $state > 0 ? Money::format($state, $r->currency) : 'Free'),
                    Infolists\Components\TextEntry::make('min_age')->label('Minimum age')->placeholder('—'),
                    Infolists\Components\TextEntry::make('description')->columnSpanFull()->placeholder('—'),
                ]),
        ]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->defaultSort('created_at', 'desc')
            ->modifyQueryUsing(fn (Builder $query) => $query->with(['professional', 'category'])
                ->withCount(['activeMembers', 'meetings']))
            ->columns([
                Tables\Columns\TextColumn::make('title')->searchable()->limit(40),
                Tables\Columns\TextColumn::make('professional.name')->label('Host')->searchable(),
                Tables\Columns\TextColumn::make('category.name')->label('Pillar')->badge()->placeholder('—'),
                Tables\Columns\TextColumn::make('active_members_count')->label('Members')->alignRight()
                    ->formatStateUsing(fn ($state, TherapyGroup $r) => $state.' / '.$r->max_members),
                Tables\Columns\TextColumn::make('meetings_count')->label('Meetings')->alignRight(),
                Tables\Columns\TextColumn::make('price_cents')->label('Price')->alignRight()
                    ->formatStateUsing(fn ($state, TherapyGroup $r) => (int) $state > 0 ? Money::format($state, $r->currency) : 'Free'),
                Tables\Columns\TextColumn::make('status')->badge()->color(fn ($state) => $state === 'active' ? 'success' : 'gray'),
            ])
            ->filters([
                Tables\Filters\SelectFilter::make('status')->options(['active' => 'Active', 'archived' => 'Archived']),
                Tables\Filters\SelectFilter::make('category')->label('Pillar')->relationship('category', 'name'),
            ])
            ->actions([
                Tables\Actions\ViewAction::make(),
                Tables\Actions\Action::make('archive')
                    ->icon('heroicon-o-archive-box')
                    ->color('danger')
                    ->visible(fn (TherapyGroup $r) => $r->status === 'active')
                    ->modalDescription('The group disappears from the apps and nobody can join. Scheduled meetings are not cancelled; cancel them from the group page first.')
                    ->form([Forms\Components\Textarea::make('reason')->label('Reason (sent to the host)')->required()->maxLength(500)])
                    ->action(fn (TherapyGroup $record, array $data) => Money::attempt(function () use ($record, $data) {
                        $record->update(['status' => 'archived', 'is_open' => false]);
                        $record->professional?->notify(new AdminMessageNotification(
                            'Your group was archived', "Akilil support archived \"{$record->title}\". Reason: {$data['reason']}",
                        ));
                    }, 'Group archived')),
                Tables\Actions\Action::make('reactivate')
                    ->icon('heroicon-o-arrow-uturn-left')
                    ->color('success')
                    ->visible(fn (TherapyGroup $r) => $r->status === 'archived')
                    ->requiresConfirmation()
                    ->action(fn (TherapyGroup $record) => $record->update(['status' => 'active'])),
            ]);
    }

    public static function getRelations(): array
    {
        return [RelationManagers\MeetingsRelationManager::class];
    }

    public static function getPages(): array
    {
        return [
            'index' => Pages\ListTherapyGroups::route('/'),
            'view'  => Pages\ViewTherapyGroup::route('/{record}'),
        ];
    }
}
