<?php

namespace App\Filament\Resources;

use App\Filament\Concerns\StaffAccess;
use App\Filament\Resources\CommunityChannelResource\Pages;
use App\Models\CommunityChannel;
use Filament\Forms;
use Filament\Forms\Form;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Str;

/** The circles people can open from Community in the client app. */
class CommunityChannelResource extends Resource
{
    use StaffAccess;

    protected static ?string $model = CommunityChannel::class;
    protected static ?string $navigationIcon = 'heroicon-o-chat-bubble-oval-left-ellipsis';
    protected static ?string $navigationGroup = 'Community';
    protected static ?string $navigationLabel = 'Circles';
    protected static ?string $modelLabel = 'circle';
    protected static ?string $pluralModelLabel = 'circles';
    protected static ?int $navigationSort = 5;
    protected static array $staffRoles = ['admin', 'moderator'];

    public static function form(Form $form): Form
    {
        return $form->schema([
            Forms\Components\TextInput::make('name')->required()->maxLength(80)
                ->live(onBlur: true)
                ->afterStateUpdated(fn ($state, Forms\Set $set, ?CommunityChannel $record) => $record ? null : $set('slug', Str::slug($state))),
            Forms\Components\TextInput::make('slug')->required()->maxLength(64)->unique(ignoreRecord: true),
            Forms\Components\Textarea::make('description')->label('What it is for')->rows(2)->maxLength(240)
                ->helperText('Shown under the name in the app.'),
            Forms\Components\Select::make('channel_type')->label('Kind')->required()->default('support_circle')
                ->options(['support_circle' => 'Support circle', 'challenge' => 'Challenge', 'discipline_talk' => 'Habits & focus', 'announcement' => 'Announcements']),
            Forms\Components\Toggle::make('is_archived')->label('Archived (hidden from the app)'),
            Forms\Components\Hidden::make('created_by')->default(fn () => Auth::id()),
        ]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->defaultSort('name')
            ->columns([
                Tables\Columns\TextColumn::make('name')->searchable()->description(fn (CommunityChannel $record) => $record->description),
                Tables\Columns\TextColumn::make('member_count')->label('Members')->alignRight()->sortable(),
                Tables\Columns\TextColumn::make('posts_count')->label('Posts')->counts('posts')->alignRight(),
                Tables\Columns\IconColumn::make('is_archived')->label('Archived')->boolean()
                    ->trueColor('gray')->falseIcon('heroicon-o-minus')->falseColor('gray'),
            ])
            ->actions([Tables\Actions\EditAction::make()]);
    }

    public static function getPages(): array
    {
        return [
            'index'  => Pages\ListCommunityChannels::route('/'),
            'create' => Pages\CreateCommunityChannel::route('/create'),
            'edit'   => Pages\EditCommunityChannel::route('/{record}/edit'),
        ];
    }
}
