<?php

namespace App\Filament\Resources\ProfessionalProfileResource\RelationManagers;

use App\Filament\Support\Money;
use App\Models\AuditLog;
use App\Models\ProfessionalDocument;
use App\Notifications\AdminMessageNotification;
use Filament\Forms;
use Filament\Resources\RelationManagers\RelationManager;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Storage;

/** Licences, IDs and certificates uploaded during Pro onboarding. */
class DocumentsRelationManager extends RelationManager
{
    protected static string $relationship = 'documents';
    protected static ?string $title = 'Verification documents';

    public const TYPES = [
        'government_id' => 'Government ID', 'professional_license' => 'Professional licence', 'degree' => 'Degree',
        'certification' => 'Certification', 'background_check' => 'Background check', 'other' => 'Other',
    ];

    public function isReadOnly(): bool
    {
        return false;
    }

    public function table(Table $table): Table
    {
        return $table
            ->recordTitleAttribute('original_filename')
            ->columns([
                Tables\Columns\TextColumn::make('document_type')->label('Type')
                    ->formatStateUsing(fn ($state) => self::TYPES[$state] ?? $state),
                Tables\Columns\TextColumn::make('original_filename')->label('File')->limit(40),
                Tables\Columns\TextColumn::make('size_bytes')->label('Size')
                    ->formatStateUsing(fn ($state) => number_format($state / 1024, 0).' KB'),
                Tables\Columns\TextColumn::make('created_at')->label('Uploaded')->since(),
                Tables\Columns\TextColumn::make('review_status')->label('Review')->badge()
                    ->color(fn ($state) => match ($state) {
                        'approved' => 'success', 'rejected' => 'danger', 'reupload_required' => 'warning', default => 'gray',
                    }),
                Tables\Columns\TextColumn::make('review_notes')->label('Notes')->limit(40)->placeholder('—'),
            ])
            ->actions([
                Tables\Actions\Action::make('open')
                    ->icon('heroicon-o-arrow-top-right-on-square')
                    ->color('gray')
                    ->action(function (ProfessionalDocument $record) {
                        $disk = Storage::disk(config('filesystems.private_disk', 'local'));
                        if (! $disk->exists($record->file_path)) {
                            \Filament\Notifications\Notification::make()->title('The file is missing from storage')->danger()->send();

                            return null;
                        }
                        AuditLog::create([
                            'admin_id' => Auth::id(), 'action' => 'media:read',
                            'subject_type' => ProfessionalDocument::class, 'subject_id' => $record->id,
                            'after' => ['path' => $record->file_path], 'ip_address' => request()->ip(), 'route' => request()->path(),
                        ]);

                        return $disk->download($record->file_path, $record->original_filename);
                    }),
                Tables\Actions\Action::make('approve')
                    ->icon('heroicon-o-check')
                    ->color('success')
                    ->visible(fn (ProfessionalDocument $record) => $record->review_status !== 'approved')
                    ->action(fn (ProfessionalDocument $record) => Money::attempt(fn () => $record->update([
                        'review_status' => 'approved', 'reviewed_by' => Auth::id(), 'reviewed_at' => now(),
                    ]), 'Document approved')),
                Tables\Actions\Action::make('reupload')
                    ->label('Ask for a new copy')
                    ->icon('heroicon-o-arrow-path')
                    ->color('warning')
                    ->form([Forms\Components\Textarea::make('notes')->label('What is wrong (sent to them)')->required()->maxLength(500)])
                    ->action(fn (ProfessionalDocument $record, array $data) => Money::attempt(function () use ($record, $data) {
                        $record->update([
                            'review_status' => 'reupload_required', 'review_notes' => $data['notes'],
                            'reviewed_by' => Auth::id(), 'reviewed_at' => now(),
                        ]);
                        $record->user?->notify(new AdminMessageNotification(
                            'Please upload your '.strtolower(self::TYPES[$record->document_type] ?? 'document').' again',
                            $data['notes'],
                        ));
                    }, 'They have been asked for a new copy')),
                Tables\Actions\Action::make('reject')
                    ->icon('heroicon-o-x-mark')
                    ->color('danger')
                    ->visible(fn (ProfessionalDocument $record) => $record->review_status !== 'rejected')
                    ->form([Forms\Components\Textarea::make('notes')->label('Reason')->required()->maxLength(500)])
                    ->action(fn (ProfessionalDocument $record, array $data) => Money::attempt(fn () => $record->update([
                        'review_status' => 'rejected', 'review_notes' => $data['notes'],
                        'reviewed_by' => Auth::id(), 'reviewed_at' => now(),
                    ]), 'Document rejected')),
            ]);
    }
}
