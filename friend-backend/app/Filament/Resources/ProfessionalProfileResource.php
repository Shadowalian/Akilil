<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\ProfessionalProfileResource\Pages;
use App\Models\ProfessionalProfile;
use App\Notifications\ProfessionalVerifiedNotification;
use Filament\Forms;
use Filament\Infolists;
use Filament\Forms\Form;
use Filament\Notifications\Notification;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;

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
                        ])->required(),
                    Forms\Components\TextInput::make('rejection_reason')->visible(fn ($get) => $get('verification_status') === 'rejected'),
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
                    Infolists\Components\TextEntry::make('bio')->columnSpanFull()->placeholder('—'),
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
                        'pending' => 'Pending',
                        'in_review' => 'In review',
                        'approved' => 'Approved',
                        'rejected' => 'Rejected',
                    ]),
            ])
            ->actions([
                Tables\Actions\Action::make('approve')
                    ->icon('heroicon-o-check-circle')
                    ->color('success')
                    ->visible(fn (ProfessionalProfile $r) => in_array($r->verification_status, ['pending', 'in_review']))
                    ->requiresConfirmation()
                    ->action(function (ProfessionalProfile $record) {
                        $record->update([
                            'verification_status' => 'approved',
                            'badge_active'        => true,
                            'badge_issued_at'     => now(),
                            'badge_issued_by'     => auth()->id(),
                            'is_accepting_clients'=> true,
                        ]);
                        $record->user?->notify(new ProfessionalVerifiedNotification($record));
                        Notification::make()->title('Professional approved')->success()->send();
                    }),
                Tables\Actions\Action::make('reject')
                    ->icon('heroicon-o-x-circle')
                    ->color('danger')
                    ->visible(fn (ProfessionalProfile $r) => in_array($r->verification_status, ['pending', 'in_review']))
                    ->requiresConfirmation()
                    ->form([
                        Forms\Components\TextInput::make('rejection_reason')->required(),
                    ])
                    ->action(function (ProfessionalProfile $record, array $data) {
                        $record->update([
                            'verification_status' => 'rejected',
                            'is_accepting_clients'=> false,
                        ]);
                        $record->user?->notify(new \App\Notifications\AdminMessageNotification(
                            subject: 'Your Akilil verification was not approved',
                            body: 'Reason: ' . $data['rejection_reason'],
                        ));
                        Notification::make()->title('Professional rejected')->warning()->send();
                    }),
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

    public static function getRelations(): array
    {
        return [ProfessionalProfileResource\RelationManagers\DocumentsRelationManager::class];
    }

    public static function getNavigationBadge(): ?string
    {
        $n = ProfessionalProfile::whereIn('verification_status', ['pending', 'in_review'])->count();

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