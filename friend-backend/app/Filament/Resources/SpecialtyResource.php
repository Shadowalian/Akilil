<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\SpecialtyResource\Pages;
use App\Models\Specialty;
use Filament\Forms;
use Filament\Forms\Form;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Support\Str;

/** What professionals can say they help with, per pillar. */
class SpecialtyResource extends Resource
{
    use StaffAccess;

    protected static ?string $model = Specialty::class;
    protected static ?string $navigationIcon = 'heroicon-o-tag';
    protected static ?string $navigationGroup = 'Catalog';
    protected static ?string $navigationLabel = 'Specialties';
    protected static ?string $pluralModelLabel = 'specialties';
    protected static ?int $navigationSort = 20;
    protected static array $staffRoles = ['admin'];

    public static function form(Form $form): Form
    {
        return $form->schema([
            Forms\Components\Select::make('category_id')->label('Pillar')->relationship('category', 'name')->required(),
            Forms\Components\TextInput::make('name')->required()->maxLength(128)
                ->live(onBlur: true)
                ->afterStateUpdated(fn ($state, Forms\Set $set, ?Specialty $record) => $record ? null : $set('slug', Str::slug($state))),
            Forms\Components\TextInput::make('slug')->required()->maxLength(64),
            Forms\Components\Toggle::make('is_active')->label('Shown in the apps')->default(true),
        ]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->defaultSort('name')
            ->columns([
                Tables\Columns\TextColumn::make('name')->searchable()->sortable(),
                Tables\Columns\TextColumn::make('category.name')->label('Pillar')->badge(),
                Tables\Columns\TextColumn::make('slug')->color('gray'),
                Tables\Columns\ToggleColumn::make('is_active')->label('Shown'),
            ])
            ->filters([Tables\Filters\SelectFilter::make('category')->label('Pillar')->relationship('category', 'name')])
            ->actions([Tables\Actions\EditAction::make()]);
    }

    public static function getPages(): array
    {
        return ['index' => Pages\ListSpecialties::route('/')];
    }
}
