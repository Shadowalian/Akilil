<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\CommunityReportResource\Pages;
use App\Filament\Support\Money;
use App\Models\CommunityPost;
use App\Models\CommunityReport;
use Filament\Forms;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Facades\Auth;

class CommunityReportResource extends Resource
{
    use StaffAccess;

    protected static ?string $modelLabel = 'report';
    protected static ?string $pluralModelLabel = 'community reports';

    protected static ?string $model = CommunityReport::class;
    protected static ?string $navigationIcon = 'heroicon-o-flag';
    protected static ?string $navigationGroup = 'Community';
    protected static ?string $navigationLabel = 'Reports';
    protected static ?int $navigationSort = 20;
    protected static array $staffRoles = ['admin', 'moderator'];

    public const REASONS = [
        'spam' => 'Spam', 'harassment' => 'Harassment', 'self_harm_concern' => 'Self-harm concern',
        'misinformation' => 'Misinformation', 'inappropriate' => 'Inappropriate', 'other' => 'Other',
    ];

    public const STATUSES = ['pending' => 'Open', 'in_review' => 'In review', 'action_taken' => 'Action taken', 'dismissed' => 'Dismissed'];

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
        $n = CommunityReport::whereIn('status', ['pending', 'in_review'])->count();

        return $n > 0 ? (string) $n : null;
    }

    public static function getNavigationBadgeColor(): ?string
    {
        return 'danger';
    }

    public static function table(Table $table): Table
    {
        return $table
            ->defaultSort('created_at', 'desc')
            ->modifyQueryUsing(fn (Builder $query) => $query->with(['reporter', 'subject']))
            ->columns([
                Tables\Columns\TextColumn::make('created_at')->label('Reported')->since()->sortable(),
                Tables\Columns\TextColumn::make('reporter.name')->label('By')->searchable(),
                Tables\Columns\TextColumn::make('reason')->badge()
                    ->formatStateUsing(fn ($state) => self::REASONS[$state] ?? $state)
                    ->color(fn ($state) => $state === 'self_harm_concern' ? 'danger' : 'warning'),
                Tables\Columns\TextColumn::make('subject_preview')->label('Content')->wrap()->limit(80)
                    ->state(fn (CommunityReport $r) => $r->subject?->content ?? '(deleted)'),
                Tables\Columns\TextColumn::make('description')->label('Their note')->limit(50)->placeholder('—')->toggleable(),
                Tables\Columns\TextColumn::make('status')->badge()
                    ->formatStateUsing(fn ($state) => self::STATUSES[$state] ?? $state)
                    ->color(fn ($state) => match ($state) {
                        'pending' => 'warning', 'in_review' => 'info', 'action_taken' => 'success', default => 'gray',
                    }),
            ])
            ->filters([
                Tables\Filters\SelectFilter::make('status')->options(self::STATUSES)->default('pending'),
                Tables\Filters\SelectFilter::make('reason')->options(self::REASONS),
            ])
            ->actions([
                Tables\Actions\Action::make('uphold')
                    ->label('Remove content')
                    ->icon('heroicon-o-trash')
                    ->color('danger')
                    ->visible(fn (CommunityReport $r) => in_array($r->status, ['pending', 'in_review'], true))
                    ->form([Forms\Components\Textarea::make('notes')->label('Notes')->maxLength(1000)])
                    ->action(fn (CommunityReport $record, array $data) => Money::attempt(function () use ($record, $data) {
                        if ($record->subject instanceof CommunityPost || $record->subject instanceof \App\Models\CommunityComment) {
                            $record->subject->update(['moderation_status' => 'removed']);
                        }
                        // Close every open report about the same content.
                        CommunityReport::where('subject_type', $record->subject_type)
                            ->where('subject_id', $record->subject_id)
                            ->whereIn('status', ['pending', 'in_review'])
                            ->update([
                                'status' => 'action_taken', 'resolved_by' => Auth::id(),
                                'resolved_at' => now(), 'resolution_notes' => $data['notes'] ?? null,
                            ]);
                    }, 'Content removed and report closed')),
                Tables\Actions\Action::make('dismiss')
                    ->icon('heroicon-o-x-mark')
                    ->color('gray')
                    ->visible(fn (CommunityReport $r) => in_array($r->status, ['pending', 'in_review'], true))
                    ->form([Forms\Components\Textarea::make('notes')->label('Why it is fine')->maxLength(1000)])
                    ->action(fn (CommunityReport $record, array $data) => Money::attempt(fn () => $record->update([
                        'status' => 'dismissed', 'resolved_by' => Auth::id(),
                        'resolved_at' => now(), 'resolution_notes' => $data['notes'] ?? null,
                    ]), 'Report dismissed')),
            ]);
    }

    public static function getPages(): array
    {
        return ['index' => Pages\ListCommunityReports::route('/')];
    }
}
