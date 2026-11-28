<?php

namespace App\Filament\Resources\UserResource\Pages;

use App\Filament\Resources\UserResource;
use Filament\Actions;
use Filament\Resources\Pages\ViewRecord;

class ViewUser extends ViewRecord
{
    protected static string $resource = UserResource::class;

    protected function getHeaderActions(): array
    {
        return [
            Actions\EditAction::make(),
            Actions\ActionGroup::make(UserResource::accountActions(Actions\Action::class))
                ->label('Actions')->button()->icon('heroicon-m-ellipsis-vertical'),
        ];
    }

    public function getRelationManagers(): array
    {
        return [];
    }
}
