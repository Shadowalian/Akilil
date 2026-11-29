<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\RatingReviewResource\Pages;
use App\Filament\Support\Money;
use App\Models\ProfessionalProfile;
use App\Models\RatingReview;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;

/** Session reviews. Hiding one also takes it out of the professional's rating. */
class RatingReviewResource extends Resource
{
    use StaffAccess;

    protected static ?string $model = RatingReview::class;
    protected static ?string $navigationIcon = 'heroicon-o-star';
    protected static ?string $navigationGroup = 'Community';
    protected static ?string $navigationLabel = 'Reviews';
    protected static ?int $navigationSort = 30;
    protected static array $staffRoles = ['admin', 'moderator'];

    public static function canCreate(): bool
    {
        return false;
    }

    public static function canEdit($record): bool
    {
        return false;
    }

    public static function getNavigationBadge(): ?string
    {
        $n = RatingReview::where('status', 'reported')->count();

        return $n > 0 ? (string) $n : null;
    }

    public static function table(Table $table): Table
    {
        return $table
            ->defaultSort('created_at', 'desc')
            ->modifyQueryUsing(fn (Builder $query) => $query->with(['client', 'professional']))
            ->columns([
                Tables\Columns\TextColumn::make('created_at')->label('When')->since()->sortable(),
                Tables\Columns\TextColumn::make('professional.name')->label('Professional')->searchable(),
                Tables\Columns\TextColumn::make('client.name')->label('By')
                    ->formatStateUsing(fn ($state, RatingReview $record) => $record->is_anonymous ? $state.' (shown as anonymous)' : $state),
                Tables\Columns\TextColumn::make('rating')->formatStateUsing(fn ($state) => str_repeat('★', (int) $state).str_repeat('☆', 5 - (int) $state))
                    ->color('warning')->sortable(),
                Tables\Columns\TextColumn::make('comment')->wrap()->limit(90)->placeholder('—'),
                Tables\Columns\TextColumn::make('status')->badge()->color(fn ($state) => match ($state) {
                    'visible' => 'success', 'reported' => 'warning', default => 'danger',
                }),
            ])
            ->filters([
                Tables\Filters\SelectFilter::make('status')->options([
                    'visible' => 'Visible', 'reported' => 'Reported', 'hidden' => 'Hidden', 'removed' => 'Removed',
                ]),
                Tables\Filters\SelectFilter::make('rating')->options([1 => '1 star', 2 => '2 stars', 3 => '3 stars', 4 => '4 stars', 5 => '5 stars']),
            ])
            ->actions([
                Tables\Actions\Action::make('hide')
                    ->icon('heroicon-o-eye-slash')
                    ->color('danger')
                    ->visible(fn (RatingReview $record) => in_array($record->status, ['visible', 'reported'], true))
                    ->requiresConfirmation()
                    ->action(fn (RatingReview $record) => Money::attempt(function () use ($record) {
                        $record->update(['status' => 'hidden']);
                        self::recalculate($record->professional_user_id);
                    }, 'Review hidden')),
                Tables\Actions\Action::make('show')
                    ->label('Show again')
                    ->icon('heroicon-o-eye')
                    ->color('success')
                    ->visible(fn (RatingReview $record) => in_array($record->status, ['hidden', 'reported'], true))
                    ->requiresConfirmation()
                    ->action(fn (RatingReview $record) => Money::attempt(function () use ($record) {
                        $record->update(['status' => 'visible']);
                        self::recalculate($record->professional_user_id);
                    }, 'Review visible again')),
            ]);
    }

    /** Keep the professional's average honest after moderation. */
    public static function recalculate(int $professionalUserId): void
    {
        $visible = RatingReview::where('professional_user_id', $professionalUserId)->where('status', 'visible');
        ProfessionalProfile::where('user_id', $professionalUserId)->update([
            'rating_avg'   => round((float) ($visible->clone()->avg('rating') ?? 0), 2),
            'rating_count' => $visible->clone()->count(),
        ]);
    }

    public static function getPages(): array
    {
        return ['index' => Pages\ListRatingReviews::route('/')];
    }
}
