<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\SubscriptionPlanResource\Pages;
use App\Filament\Support\Money;
use App\Models\SubscriptionPlan;
use Filament\Forms;
use Filament\Forms\Form;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;

class SubscriptionPlanResource extends Resource
{
    use StaffAccess;

    protected static ?string $model = SubscriptionPlan::class;
    protected static ?string $navigationIcon = 'heroicon-o-sparkles';
    protected static ?string $navigationGroup = 'Finance';
    protected static ?string $navigationLabel = 'Plans';
    protected static ?int $navigationSort = 40;
    protected static array $staffRoles = ['admin'];

    public static function form(Form $form): Form
    {
        return $form->schema([
            Forms\Components\Section::make()
                ->columns(2)
                ->schema([
                    Forms\Components\TextInput::make('name')->required()->maxLength(128)
                        ->live(onBlur: true)
                        ->afterStateUpdated(fn ($state, Forms\Set $set, ?SubscriptionPlan $record) => $record ? null : $set('slug', \Illuminate\Support\Str::slug($state))),
                    Forms\Components\TextInput::make('slug')->required()->maxLength(64)->unique(ignoreRecord: true)
                        ->helperText('Used by the apps. Do not change once people subscribe.'),
                    Forms\Components\TextInput::make('price')->label('Price ('.config('akilil.currency').')')
                        ->numeric()->minValue(0)->required()
                        ->formatStateUsing(fn (?SubscriptionPlan $record) => $record ? $record->price_cents / 100 : null)
                        ->dehydrateStateUsing(fn ($state) => (int) round(((float) $state) * 100))
                        ->dehydratedWhenHidden()
                        ->statePath('price_cents'),
                    Forms\Components\Select::make('interval')->required()->default('monthly')
                        ->options(['monthly' => 'Monthly', 'quarterly' => 'Every 3 months', 'yearly' => 'Yearly']),
                    Forms\Components\TextInput::make('trial_days')->numeric()->minValue(0)->maxValue(90)->default(0),
                    Forms\Components\TextInput::make('sort_order')->numeric()->default(0),
                    Forms\Components\Textarea::make('description')->rows(3)->columnSpanFull(),
                    Forms\Components\TagsInput::make('features')->placeholder('Add a line shown on the plan card')->columnSpanFull(),
                    Forms\Components\Toggle::make('is_active')->label('Offered in the apps')->default(true),
                    Forms\Components\Hidden::make('currency')->default(fn () => config('akilil.currency')),
                ]),
        ]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->defaultSort('sort_order')
            ->reorderable('sort_order')
            ->columns([
                Tables\Columns\TextColumn::make('name')->searchable(),
                Tables\Columns\TextColumn::make('price_cents')->label('Price')
                    ->formatStateUsing(fn ($state, SubscriptionPlan $record) => Money::format($state, $record->currency)),
                Tables\Columns\TextColumn::make('interval'),
                Tables\Columns\TextColumn::make('trial_days')->label('Trial')->suffix(' days'),
                Tables\Columns\ToggleColumn::make('is_active')->label('Offered'),
            ])
            ->actions([Tables\Actions\EditAction::make()]);
    }

    public static function getPages(): array
    {
        return [
            'index'  => Pages\ListSubscriptionPlans::route('/'),
            'create' => Pages\CreateSubscriptionPlan::route('/create'),
            'edit'   => Pages\EditSubscriptionPlan::route('/{record}/edit'),
        ];
    }
}
