<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\CommunityPostResource\Pages;
use App\Filament\Support\Money;
use App\Models\CommunityPost;
use App\Notifications\AdminMessageNotification;
use Filament\Forms;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;

class CommunityPostResource extends Resource
{
    use StaffAccess;

    protected static ?string $modelLabel = 'post';
    protected static ?string $pluralModelLabel = 'community posts';

    protected static ?string $model = CommunityPost::class;
    protected static ?string $navigationIcon = 'heroicon-o-chat-bubble-left-right';
    protected static ?string $navigationGroup = 'Community';
    protected static ?string $navigationLabel = 'Posts';
    protected static ?int $navigationSort = 10;
    protected static array $staffRoles = ['admin', 'moderator'];

    public const STATUSES = ['visible' => 'Visible', 'pending_review' => 'Needs review', 'hidden' => 'Hidden', 'removed' => 'Removed'];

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
        $n = CommunityPost::where('moderation_status', 'pending_review')->count();

        return $n > 0 ? (string) $n : null;
    }

    public static function table(Table $table): Table
    {
        return $table
            ->defaultSort('created_at', 'desc')
            ->modifyQueryUsing(fn (Builder $query) => $query->with(['author', 'channel'])->withCount('reports'))
            ->columns([
                Tables\Columns\TextColumn::make('created_at')->label('Posted')->since()->sortable(),
                Tables\Columns\TextColumn::make('author.name')->label('Author')->searchable(),
                Tables\Columns\TextColumn::make('channel.name')->label('Channel')->badge()->color('gray'),
                Tables\Columns\TextColumn::make('content')->label('Post')->limit(80)->wrap()->searchable(),
                Tables\Columns\TextColumn::make('reports_count')->label('Reports')->alignRight()->sortable()
                    ->color(fn ($state) => $state > 0 ? 'danger' : 'gray'),
                Tables\Columns\TextColumn::make('moderation_status')->label('Status')->badge()
                    ->formatStateUsing(fn ($state) => self::STATUSES[$state] ?? $state)
                    ->color(fn ($state) => match ($state) {
                        'visible' => 'success', 'pending_review' => 'warning', 'hidden', 'removed' => 'danger', default => 'gray',
                    }),
            ])
            ->filters([
                Tables\Filters\SelectFilter::make('moderation_status')->label('Status')->options(self::STATUSES),
                Tables\Filters\SelectFilter::make('channel')->relationship('channel', 'name'),
                Tables\Filters\Filter::make('reported')->toggle()->query(fn (Builder $query) => $query->has('reports')),
            ])
            ->actions([
                Tables\Actions\Action::make('read')
                    ->icon('heroicon-o-eye')
                    ->color('gray')
                    ->modalHeading(fn (CommunityPost $r) => 'Post by '.($r->author?->name ?? 'unknown'))
                    ->modalContent(fn (CommunityPost $r) => new \Illuminate\Support\HtmlString(
                        '<div style="white-space:pre-wrap;line-height:1.55">'.e($r->content).'</div>'))
                    ->modalSubmitAction(false)
                    ->modalCancelActionLabel('Close'),
                Tables\Actions\Action::make('hide')
                    ->icon('heroicon-o-eye-slash')
                    ->color('danger')
                    ->visible(fn (CommunityPost $r) => in_array($r->moderation_status, ['visible', 'pending_review'], true))
                    ->form([
                        Forms\Components\Textarea::make('reason')->label('Reason (sent to the author)')->required()->maxLength(500),
                    ])
                    ->action(fn (CommunityPost $record, array $data) => Money::attempt(function () use ($record, $data) {
                        $record->update(['moderation_status' => 'hidden']);
                        $record->author?->notify(new AdminMessageNotification(
                            'Your community post was hidden',
                            'A moderator hid your post because it breaks the community guidelines. Reason: '.$data['reason'],
                        ));
                    }, 'Post hidden')),
                Tables\Actions\Action::make('restore')
                    ->label('Show again')
                    ->icon('heroicon-o-eye')
                    ->color('success')
                    ->visible(fn (CommunityPost $r) => in_array($r->moderation_status, ['hidden', 'pending_review'], true))
                    ->requiresConfirmation()
                    ->action(fn (CommunityPost $record) => Money::attempt(
                        fn () => $record->update(['moderation_status' => 'visible']), 'Post visible again')),
            ])
            ->bulkActions([
                Tables\Actions\BulkAction::make('hide_bulk')
                    ->label('Hide selected')
                    ->color('danger')
                    ->requiresConfirmation()
                    ->action(fn ($records) => $records->each->update(['moderation_status' => 'hidden'])),
            ]);
    }

    public static function getPages(): array
    {
        return ['index' => Pages\ListCommunityPosts::route('/')];
    }
}
