<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\AppointmentResource\Pages;
use App\Filament\Support\Money;
use App\Models\Appointment;
use App\Services\AdminOperations;
use Filament\Forms;
use Filament\Infolists;
use Filament\Infolists\Infolist;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;

/** Every one-to-one, couples, family and cooking session booked in the apps. */
class AppointmentResource extends Resource
{
    use StaffAccess;

    protected static ?string $model = Appointment::class;
    protected static ?string $navigationIcon = 'heroicon-o-calendar-days';
    protected static ?string $navigationGroup = 'Care';
    protected static ?string $navigationLabel = 'Bookings';
    protected static ?string $modelLabel = 'booking';
    protected static ?int $navigationSort = 1;
    protected static array $staffRoles = ['admin', 'support'];

    public const STATUSES = [
        'pending' => 'Pending', 'confirmed' => 'Confirmed', 'rescheduled' => 'Rescheduled',
        'in_progress' => 'In progress', 'completed' => 'Completed', 'cancelled' => 'Cancelled', 'no_show' => 'No-show',
    ];

    public const FORMATS = [
        'individual' => 'Individual', 'couples' => 'Couples', 'family' => 'Family', 'child' => 'Child', 'teen' => 'Teen',
    ];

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
            Infolists\Components\Section::make('Session')
                ->columns(4)
                ->schema([
                    Infolists\Components\TextEntry::make('scheduled_at')->label('When')->dateTime('D, M j, Y · g:i A'),
                    Infolists\Components\TextEntry::make('duration_minutes')->label('Length')->suffix(' min'),
                    Infolists\Components\TextEntry::make('status')->badge()
                        ->formatStateUsing(fn ($state) => self::STATUSES[$state] ?? $state)->color(fn ($state) => self::statusColor($state)),
                    Infolists\Components\TextEntry::make('care_format')->label('Format')
                        ->formatStateUsing(fn ($state) => self::FORMATS[$state] ?? 'Individual'),
                    Infolists\Components\TextEntry::make('client.name')->label('Booked by')
                        ->url(fn (Appointment $r) => $r->user_id ? UserResource::getUrl('view', ['record' => $r->user_id]) : null),
                    Infolists\Components\TextEntry::make('dependent.name')->label('For (family member)')->placeholder('Themselves'),
                    Infolists\Components\TextEntry::make('professional.name')->label('Professional')
                        ->url(fn (Appointment $r) => $r->professional_user_id ? UserResource::getUrl('view', ['record' => $r->professional_user_id]) : null),
                    Infolists\Components\TextEntry::make('professionalProfile.category.name')->label('Pillar')->badge(),
                    Infolists\Components\TextEntry::make('recipe.title')->label('Recipe')->placeholder('—'),
                    Infolists\Components\TextEntry::make('ingredients_confirmed_at')->label('Ingredients ready')->dateTime()->placeholder('—'),
                    Infolists\Components\TextEntry::make('user_timezone')->label('Client time zone'),
                    Infolists\Components\TextEntry::make('professional_timezone')->label('Professional time zone'),
                ]),
            Infolists\Components\Section::make('Money')
                ->columns(4)
                ->schema([
                    Infolists\Components\TextEntry::make('price_cents')->label('Paid')
                        ->formatStateUsing(fn ($state, Appointment $r) => (int) $state > 0 ? Money::format($state, $r->currency) : 'Free'),
                    Infolists\Components\TextEntry::make('refunded_cents')->label('Refunded')
                        ->formatStateUsing(fn ($state, Appointment $r) => Money::format($state, $r->currency)),
                    Infolists\Components\TextEntry::make('cancelled_at')->dateTime()->placeholder('—'),
                    Infolists\Components\TextEntry::make('cancellation_reason')->label('Cancellation reason')->placeholder('—'),
                ]),
            Infolists\Components\Section::make('Participants')
                ->visible(fn (Appointment $r) => $r->participants()->exists())
                ->schema([
                    Infolists\Components\RepeatableEntry::make('participants')
                        ->columns(4)
                        ->schema([
                            Infolists\Components\TextEntry::make('name'),
                            Infolists\Components\TextEntry::make('email'),
                            Infolists\Components\TextEntry::make('role'),
                            Infolists\Components\TextEntry::make('status')->badge(),
                        ]),
                ]),
            Infolists\Components\Section::make('Client note')
                ->visible(fn (Appointment $r) => filled($r->client_note))
                ->schema([Infolists\Components\TextEntry::make('client_note')->hiddenLabel()]),
        ]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->defaultSort('scheduled_at', 'desc')
            ->modifyQueryUsing(fn (Builder $query) => $query->with(['client', 'professional', 'professionalProfile.category', 'callSession']))
            ->columns([
                Tables\Columns\TextColumn::make('id')->label('#')->sortable(),
                Tables\Columns\TextColumn::make('scheduled_at')->label('When')->dateTime('M j, Y · g:i A')->sortable(),
                Tables\Columns\TextColumn::make('client.name')->label('Client')->searchable()->placeholder('—'),
                Tables\Columns\TextColumn::make('professional.name')->label('Professional')->searchable()->placeholder('—'),
                Tables\Columns\TextColumn::make('professionalProfile.category.name')->label('Pillar')->badge()->placeholder('—'),
                Tables\Columns\TextColumn::make('care_format')->label('Format')
                    ->formatStateUsing(fn ($state) => self::FORMATS[$state] ?? 'Individual')->toggleable(),
                Tables\Columns\TextColumn::make('status')->badge()
                    ->formatStateUsing(fn ($state) => self::STATUSES[$state] ?? $state)->color(fn ($state) => self::statusColor($state)),
                Tables\Columns\TextColumn::make('price_cents')->label('Price')->alignRight()
                    ->formatStateUsing(fn ($state, Appointment $r) => (int) $state <= 0 ? 'Free' : Money::format($state, $r->currency)),
            ])
            ->filters([
                Tables\Filters\SelectFilter::make('status')->options(self::STATUSES)->multiple(),
                Tables\Filters\SelectFilter::make('care_format')->label('Format')->options(self::FORMATS),
                Tables\Filters\SelectFilter::make('pillar')
                    ->relationship('professionalProfile.category', 'name'),
                Tables\Filters\Filter::make('upcoming')->label('Upcoming only')->toggle()
                    ->query(fn (Builder $query) => $query->where('scheduled_at', '>=', now())),
            ])
            ->actions([
                Tables\Actions\ViewAction::make(),
                self::cancelAction(Tables\Actions\Action::class),
            ]);
    }

    /** @param  class-string  $action */
    public static function cancelAction(string $action)
    {
        return $action::make('cancel')
            ->label('Cancel & refund')
            ->icon('heroicon-o-x-circle')
            ->color('danger')
            ->visible(fn (Appointment $r) => in_array($r->status, ['pending', 'confirmed', 'rescheduled', 'in_progress'], true))
            ->modalDescription(fn (Appointment $r) => 'The client gets '
                .Money::format(max(0, $r->price_cents - $r->refunded_cents), $r->currency)
                .' back in their wallet. Both people are told why.')
            ->form([Forms\Components\Textarea::make('reason')->label('Reason (sent to both people)')->required()->maxLength(500)])
            ->action(fn (Appointment $record, array $data) => Money::attempt(
                fn () => app(AdminOperations::class)->cancelBooking($record, $data['reason']),
                'Booking cancelled and refunded'));
    }

    public static function statusColor(?string $state): string
    {
        return match ($state) {
            'confirmed', 'in_progress' => 'success',
            'pending', 'rescheduled'   => 'warning',
            'completed'                => 'info',
            'cancelled', 'no_show'     => 'danger',
            default                    => 'gray',
        };
    }

    public static function getPages(): array
    {
        return [
            'index' => Pages\ListAppointments::route('/'),
            'view'  => Pages\ViewAppointment::route('/{record}'),
        ];
    }
}
