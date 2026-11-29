<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\LanguageResource\Pages;
use App\Models\Language;
use Filament\Forms;
use Filament\Forms\Form;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;

/** Languages professionals can offer sessions in. */
class LanguageResource extends Resource
{
    use StaffAccess;

    protected static ?string $model = Language::class;
    protected static ?string $navigationIcon = 'heroicon-o-language';
    protected static ?string $navigationGroup = 'Catalog';
    protected static ?int $navigationSort = 30;
    protected static array $staffRoles = ['admin'];

    public static function form(Form $form): Form
    {
        return $form->schema([
            Forms\Components\TextInput::make('name')->required()->maxLength(64),
            Forms\Components\TextInput::make('code')->required()->maxLength(8)->unique(ignoreRecord: true)
                ->helperText('ISO code, e.g. am, om, ti, en.'),
            Forms\Components\Toggle::make('is_active')->label('Shown in the apps')->default(true),
        ]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->defaultSort('name')
            ->columns([
                Tables\Columns\TextColumn::make('name')->searchable()->sortable(),
                Tables\Columns\TextColumn::make('code')->badge()->color('gray'),
                Tables\Columns\ToggleColumn::make('is_active')->label('Shown'),
            ])
            ->actions([Tables\Actions\EditAction::make()]);
    }

    public static function getPages(): array
    {
        return ['index' => Pages\ListLanguages::route('/')];
    }
}
