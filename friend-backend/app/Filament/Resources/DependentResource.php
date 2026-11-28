<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\DependentResource\Pages;
use App\Models\Dependent;
use Filament\Infolists;
use Filament\Infolists\Infolist;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;

/**
 * Children and teens added by a parent or guardian. Read-only: the
 * guardian's consent record is evidence and must not be edited.
 */
class DependentResource extends Resource
{
    use StaffAccess;

    protected static ?string $model = Dependent::class;
    protected static ?string $navigationIcon = 'heroicon-o-heart';
    protected static ?string $navigationGroup = 'People';
    protected static ?string $navigationLabel = 'Family members';
    protected static ?string $modelLabel = 'family member';
    protected static ?int $navigationSort = 30;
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
                    Infolists\Components\TextEntry::make('name')->weight('bold'),
                    Infolists\Components\TextEntry::make('age')->state(fn (Dependent $r) => $r->age()),
                    Infolists\Components\TextEntry::make('relationship'),
                    Infolists\Components\TextEntry::make('gender')->placeholder('—'),
                    Infolists\Components\TextEntry::make('guardian.name')->label('Guardian')
                        ->url(fn (Dependent $r) => UserResource::getUrl('view', ['record' => $r->guardian_user_id])),
                    Infolists\Components\TextEntry::make('guardian.email')->label('Guardian email')->copyable(),
                    Infolists\Components\TextEntry::make('linkedUser.email')->label('Own teen sign-in')->placeholder('None'),
                    Infolists\Components\TextEntry::make('appointments_count')->label('Sessions')
                        ->state(fn (Dependent $r) => $r->appointments()->count()),
                ]),
            Infolists\Components\Section::make('Guardian consent')
                ->columns(3)
                ->schema([
                    Infolists\Components\TextEntry::make('consent_version')->label('Terms version'),
                    Infolists\Components\TextEntry::make('consent_accepted_at')->label('Accepted')->dateTime(),
                    Infolists\Components\TextEntry::make('consent_ip')->label('From IP')->placeholder('—'),
                ]),
        ]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->defaultSort('created_at', 'desc')
            ->modifyQueryUsing(fn (Builder $query) => $query->with('guardian'))
            ->columns([
                Tables\Columns\TextColumn::make('name')->searchable(),
                Tables\Columns\TextColumn::make('age')->state(fn (Dependent $record) => $record->age()),
                Tables\Columns\TextColumn::make('relationship')->badge()->color('gray'),
                Tables\Columns\TextColumn::make('guardian.name')->label('Guardian')->searchable(),
                Tables\Columns\TextColumn::make('consent_accepted_at')->label('Consent')->date(),
            ])
            ->actions([Tables\Actions\ViewAction::make()]);
    }

    public static function getPages(): array
    {
        return [
            'index' => Pages\ListDependents::route('/'),
            'view'  => Pages\ViewDependent::route('/{record}'),
        ];
    }
}
