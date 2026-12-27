<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\ProfessionalProfileResource\Pages;
use App\Models\ProfessionalProfile;
use App\Services\ProfessionalApplication;
use Filament\Forms;
use Filament\Infolists;
use Filament\Forms\Form;
use Filament\Notifications\Notification;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Validation\ValidationException;

class ProfessionalProfileResource extends Resource
{
    use StaffAccess;

    protected static array $staffRoles = ['admin', 'support'];

    protected static ?string $model = ProfessionalProfile::class;
    protected static ?string $navigationIcon = 'heroicon-o-user-circle';
    protected static ?string $navigationGroup = 'People';
    protected static ?string $modelLabel = 'professional';
    protected static ?string $pluralModelLabel = 'Professionals';
    protected static ?string $navigationLabel = 'Professionals';
    protected static ?int $navigationSort = 20;

    public static function form(Form $form): Form
    {
        return $form->schema([
            Forms\Components\Section::make('Profile')
                ->schema([
                    Forms\Components\Placeholder::make('who')->label('Professional')
                        ->content(fn (?ProfessionalProfile $record) => $record?->user ? $record->user->name.' · '.$record->user->email : '—'),
                    Forms\Components\Select::make('category_id')->label('Pillar')->relationship('category', 'name')->required(),
                    Forms\Components\TextInput::make('experience_years')->numeric()->minValue(0)->maxValue(70),
                    Forms\Components\Textarea::make('bio')->rows(3),
                ])
                ->columns(2),
            Forms\Components\Section::make('Verification')
                ->schema([
                    Forms\Components\Select::make('verification_status')
                        ->options([
                            'pending'    => 'Pending',
                            'in_review'  => 'In review',
                            'approved'   => 'Approved',
                            'rejected'   => 'Rejected',
                            'revoked'    => 'Revoked',
                        ])
                        ->disabled()
                        ->helperText('Use Approve, Decline or Revoke, so nobody is let in without an application.'),
                    Forms\Components\Toggle::make('badge_active')
                        ->helperText('Issue the green "verified" badge.'),
                    Forms\Components\Toggle::make('is_accepting_clients')
                        ->helperText('Allow new bookings.'),
                ])
                ->columns(2),
        ]);
    }

    public static function infolist(\Filament\Infolists\Infolist $infolist): \Filament\Infolists\Infolist
    {
        $money = fn ($state, ProfessionalProfile $record) => (int) $state > 0 ? \App\Filament\Support\Money::format($state, $record->currency) : '—';

        return $infolist->schema([
            Infolists\Components\Section::make()
                ->columns(4)
                ->schema([
                    Infolists\Components\TextEntry::make('user.name')->label('Name')->weight('bold')
                        ->url(fn (ProfessionalProfile $r) => UserResource::getUrl('view', ['record' => $r->user_id])),
                    Infolists\Components\TextEntry::make('user.email')->label('Email')->copyable(),
                    Infolists\Components\TextEntry::make('user.phone')->label('Phone')->placeholder('—')->copyable(),
                    Infolists\Components\TextEntry::make('category.name')->label('Pillar')->badge(),
                    Infolists\Components\TextEntry::make('verification_status')->label('Verification')->badge()
                        ->color(fn ($state) => match ($state) {
                            'approved' => 'success', 'pending' => 'warning', 'in_review' => 'info', default => 'danger',
                        }),
                    Infolists\Components\IconEntry::make('is_accepting_clients')->label('Taking bookings')->boolean(),
                    Infolists\Components\TextEntry::make('experience_years')->label('Experience')->suffix(' years')->placeholder('—'),
                    Infolists\Components\TextEntry::make('rating_avg')->label('Rating')
                        ->formatStateUsing(fn ($state, ProfessionalProfile $r) => number_format((float) $state, 1).' from '.$r->rating_count.' reviews'),
                    Infolists\Components\TextEntry::make('application_submitted_at')->label('Applied')->dateTime()->placeholder('Not sent yet'),
                    Infolists\Components\TextEntry::make('experience_summary')->label('Experience (only our team sees this)')->columnSpanFull()->placeholder('—'),
                    Infolists\Components\TextEntry::make('bio')->label('About them (clients see this)')->columnSpanFull()->placeholder('—'),
                    Infolists\Components\TextEntry::make('review_note')->label('Reason for the last decline')->columnSpanFull()
                        ->visible(fn (ProfessionalProfile $r) => (bool) $r->review_note),
                ]),
            Infolists\Components\Section::make('Sessions and prices')
                ->columns(4)
                ->schema([
                    Infolists\Components\TextEntry::make('hourly_rate_cents')->label('Individual')->formatStateUsing($money),
                    Infolists\Components\TextEntry::make('couples_rate_cents')->label('Couples')->formatStateUsing($money)->placeholder('—'),
                    Infolists\Components\TextEntry::make('family_rate_cents')->label('Family')->formatStateUsing($money)->placeholder('—'),
                    Infolists\Components\TextEntry::make('session_duration_minutes')->label('Session length')->suffix(' min'),
                    Infolists\Components\TextEntry::make('care_formats')->label('Formats')->badge()->placeholder('Individual'),
                    Infolists\Components\TextEntry::make('age_groups')->label('Ages')->badge()->placeholder('Adults'),
                    Infolists\Components\TextEntry::make('languages.name')->label('Languages')->badge()->placeholder('—'),
                    Infolists\Components\TextEntry::make('specialties.name')->label('Specialties')->badge()->placeholder('—'),
                    Infolists\Components\TextEntry::make('sessions_completed')->label('Sessions done'),
                    Infolists\Components\IconEntry::make('offers_free_listening')->label('Free listening')->boolean(),
                ]),
        ]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->defaultSort('id', 'desc')
            ->columns([
                Tables\Columns\TextColumn::make('id')->sortable(),
                Tables\Columns\TextColumn::make('user.name')->label('Name')->searchable(),
                Tables\Columns\TextColumn::make('user.email')->label('Email')->searchable(),
                Tables\Columns\TextColumn::make('category.name')->label('Category')->badge(),
                Tables\Columns\TextColumn::make('verification_status')
                    ->badge()
                    ->color(fn (string $state) => match ($state) {
                        'approved'  => 'success',
                        'pending'   => 'warning',
                        'rejected'  => 'danger',
                        'in_review' => 'info',
                        default     => 'gray',
                    }),
                Tables\Columns\IconColumn::make('badge_active')->boolean(),
                Tables\Columns\TextColumn::make('rating_avg')->label('Rating')->numeric(decimalPlaces: 1)->sortable(),
                Tables\Columns\IconColumn::make('is_accepting_clients')->label('Booking')->boolean(),
                Tables\Columns\TextColumn::make('created_at')->dateTime()->sortable(),
            ])
            ->filters([
                Tables\Filters\SelectFilter::make('verification_status')
                    ->options([
                        'in_review' => 'Waiting for your decision',
                        'pending' => 'Has not applied yet',
                        'approved' => 'Approved',
                        'rejected' => 'Rejected',
                    ]),
            ])
            ->actions([
                ...self::decisions(Tables\Actions\Action::class),
                Tables\Actions\Action::make('revoke')
                    ->label('Revoke verification')
                    ->icon('heroicon-o-shield-exclamation')
                    ->color('danger')
                    ->visible(fn (ProfessionalProfile $r) => $r->verification_status === 'approved' && self::isAdmin())
                    ->form([Forms\Components\Textarea::make('reason')->label('Reason (sent to them)')->required()->maxLength(500)])
                    ->action(function (ProfessionalProfile $record, array $data) {
                        $record->update(['verification_status' => 'revoked', 'badge_active' => false, 'is_accepting_clients' => false]);
                        $record->user?->notify(new \App\Notifications\AdminMessageNotification(
                            subject: 'Your Akilil verification was revoked',
                            body: 'Reason: '.$data['reason'].' Existing bookings stay in place; you cannot take new ones.',
                        ));
                        Notification::make()->title('Verification revoked')->warning()->send();
                    }),
                Tables\Actions\Action::make('toggle_bookings')
                    ->label(fn (ProfessionalProfile $r) => $r->is_accepting_clients ? 'Pause bookings' : 'Resume bookings')
                    ->icon(fn (ProfessionalProfile $r) => $r->is_accepting_clients ? 'heroicon-o-pause' : 'heroicon-o-play')
                    ->color('gray')
                    ->visible(fn (ProfessionalProfile $r) => $r->verification_status === 'approved')
                    ->requiresConfirmation()
                    ->action(fn (ProfessionalProfile $record) => $record->update(['is_accepting_clients' => ! $record->is_accepting_clients])),
                Tables\Actions\ViewAction::make(),
            ]);
    }

    /**
     * Approve and decline, for the list and for the page of one person.
     *
     * @param  class-string<\Filament\Actions\MountableAction>  $action
     */
    public static function decisions(string $action): array
    {
        $attempt = function (callable $do, string $done): void {
            try {
                $do();
                Notification::make()->title($done)->success()->send();
            } catch (ValidationException $e) {
                Notification::make()->title($e->getMessage())->danger()->send();
            }
        };

        return [
            $action::make('approve')
                ->label(fn (ProfessionalProfile $record) => $record->verification_status === 'revoked' ? 'Restore' : 'Approve')
                ->icon('heroicon-o-check-circle')
                ->color('success')
                ->visible(fn (ProfessionalProfile $record) => in_array($record->verification_status, ['in_review', 'revoked'], true))
                ->requiresConfirmation()
                ->modalDescription('Clients will be able to see and book them. Read their experience and open their papers first.')
                ->action(fn (ProfessionalProfile $record) => $attempt(
                    fn () => app(ProfessionalApplication::class)->approve($record, auth()->id()), 'Professional approved')),
            $action::make('reject')
                ->label('Decline')
                ->icon('heroicon-o-x-circle')
                ->color('danger')
                ->visible(fn (ProfessionalProfile $record) => in_array($record->verification_status, ['pending', 'in_review'], true))
                ->form([Forms\Components\Textarea::make('rejection_reason')->label('Reason (sent to them)')->required()->maxLength(500)])
                ->action(fn (ProfessionalProfile $record, array $data) => $attempt(
                    fn () => app(ProfessionalApplication::class)->decline($record, $data['rejection_reason']), 'Application declined')),
        ];
    }

    public static function getRelations(): array
    {
        return [ProfessionalProfileResource\RelationManagers\DocumentsRelationManager::class];
    }

    public static function getNavigationBadge(): ?string
    {
        $n = ProfessionalProfile::where('verification_status', 'in_review')->count();

        return $n > 0 ? (string) $n : null;
    }

    public static function getNavigationBadgeColor(): ?string
    {
        return 'warning';
    }

    public static function getPages(): array
    {
        return [
            'index' => Pages\ListProfessionalProfiles::route('/'),
            'view'  => Pages\ViewProfessionalProfile::route('/{record}'),
            'edit'  => Pages\EditProfessionalProfile::route('/{record}/edit'),
        ];
    }
}