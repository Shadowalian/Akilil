<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\RecipeResource\Pages;
use App\Filament\Support\Money;
use App\Models\Recipe;
use App\Notifications\AdminMessageNotification;
use Filament\Forms;
use Filament\Infolists;
use Filament\Infolists\Infolist;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;

/** Recipes chefs publish so clients can shop before a cooking session. */
class RecipeResource extends Resource
{
    use StaffAccess;

    protected static ?string $model = Recipe::class;
    protected static ?string $navigationIcon = 'heroicon-o-cake';
    protected static ?string $navigationGroup = 'Community';
    protected static ?string $navigationLabel = 'Recipes';
    protected static ?int $navigationSort = 40;
    protected static array $staffRoles = ['admin', 'moderator'];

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
                    Infolists\Components\TextEntry::make('professional.name')->label('Chef'),
                    Infolists\Components\TextEntry::make('status')->badge()
                        ->color(fn ($state) => $state === 'published' ? 'success' : 'gray'),
                    Infolists\Components\TextEntry::make('cuisine')->placeholder('—'),
                    Infolists\Components\TextEntry::make('difficulty'),
                    Infolists\Components\TextEntry::make('time')->label('Prep + cook')
                        ->state(fn (Recipe $r) => ($r->prep_minutes + $r->cook_minutes).' min'),
                    Infolists\Components\TextEntry::make('servings'),
                    Infolists\Components\TextEntry::make('allergens')->badge()->color('danger')->placeholder('None listed'),
                    Infolists\Components\TextEntry::make('dietary_tags')->label('Dietary')->badge()->placeholder('—'),
                    Infolists\Components\TextEntry::make('description')->columnSpanFull()->placeholder('—'),
                ]),
            Infolists\Components\Section::make('Ingredients')
                ->schema([
                    Infolists\Components\RepeatableEntry::make('ingredients')->hiddenLabel()
                        ->columns(4)
                        ->schema([
                            Infolists\Components\TextEntry::make('name')->hiddenLabel(),
                            Infolists\Components\TextEntry::make('quantity')->hiddenLabel()
                                ->formatStateUsing(fn ($state, $record) => trim($state.' '.$record->unit)),
                            Infolists\Components\TextEntry::make('substitute')->hiddenLabel()->placeholder('')
                                ->formatStateUsing(fn ($state) => $state ? 'or '.$state : ''),
                            Infolists\Components\IconEntry::make('is_optional')->hiddenLabel()->boolean(),
                        ]),
                ]),
            Infolists\Components\Section::make('Steps')
                ->schema([
                    Infolists\Components\RepeatableEntry::make('steps')->hiddenLabel()
                        ->schema([Infolists\Components\TextEntry::make('instruction')->hiddenLabel()
                            ->formatStateUsing(fn ($state, $record) => $record->position.'. '.$state)]),
                ]),
        ]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->defaultSort('created_at', 'desc')
            ->modifyQueryUsing(fn (Builder $query) => $query->with('professional')->withCount('ingredients'))
            ->columns([
                Tables\Columns\TextColumn::make('title')->searchable()->limit(40),
                Tables\Columns\TextColumn::make('professional.name')->label('Chef')->searchable(),
                Tables\Columns\TextColumn::make('cuisine')->placeholder('—'),
                Tables\Columns\TextColumn::make('ingredients_count')->label('Ingredients')->alignRight(),
                Tables\Columns\TextColumn::make('status')->badge()
                    ->color(fn ($state) => $state === 'published' ? 'success' : 'gray'),
                Tables\Columns\TextColumn::make('published_at')->label('Published')->since()->placeholder('—'),
            ])
            ->filters([
                Tables\Filters\SelectFilter::make('status')->options(['draft' => 'Draft', 'published' => 'Published', 'archived' => 'Archived by chef', 'removed' => 'Taken down']),
            ])
            ->actions([
                Tables\Actions\ViewAction::make(),
                Tables\Actions\Action::make('take_down')
                    ->icon('heroicon-o-eye-slash')
                    ->color('danger')
                    ->visible(fn (Recipe $r) => $r->status === 'published')
                    ->modalDescription('Clients can no longer see it. Sessions already booked with it keep their copy.')
                    ->form([Forms\Components\Textarea::make('reason')->label('Reason (sent to the chef)')->required()->maxLength(500)])
                    ->action(fn (Recipe $record, array $data) => Money::attempt(function () use ($record, $data) {
                        $record->update(['status' => 'removed']);
                        $record->professional?->notify(new AdminMessageNotification(
                            'Your recipe was taken down', "\"{$record->title}\" was taken down. Reason: {$data['reason']}",
                        ));
                    }, 'Recipe taken down')),
                Tables\Actions\Action::make('republish')
                    ->icon('heroicon-o-eye')
                    ->color('success')
                    ->visible(fn (Recipe $r) => $r->status === 'removed')
                    ->requiresConfirmation()
                    ->action(fn (Recipe $record) => $record->update(['status' => 'published', 'published_at' => $record->published_at ?? now()])),
            ]);
    }

    public static function getPages(): array
    {
        return [
            'index' => Pages\ListRecipes::route('/'),
            'view'  => Pages\ViewRecipe::route('/{record}'),
        ];
    }
}
