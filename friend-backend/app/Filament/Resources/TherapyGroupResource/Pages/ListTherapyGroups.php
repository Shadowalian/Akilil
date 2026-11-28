<?php

namespace App\Filament\Resources\TherapyGroupResource\Pages;

use App\Filament\Resources\TherapyGroupResource;
use Filament\Resources\Pages\ListRecords;

class ListTherapyGroups extends ListRecords
{
    protected static string $resource = TherapyGroupResource::class;

    protected function getHeaderActions(): array
    {
        return TherapyGroupResource::canCreate() ? [\Filament\Actions\CreateAction::make()] : [];
    }
}
