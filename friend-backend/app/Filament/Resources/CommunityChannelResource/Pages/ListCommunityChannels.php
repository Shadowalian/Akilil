<?php

namespace App\Filament\Resources\CommunityChannelResource\Pages;

use App\Filament\Resources\CommunityChannelResource;
use Filament\Resources\Pages\ListRecords;

class ListCommunityChannels extends ListRecords
{
    protected static string $resource = CommunityChannelResource::class;

    protected function getHeaderActions(): array
    {
        return [\Filament\Actions\CreateAction::make()->label('New circle')];
    }
}
