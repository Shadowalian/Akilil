<?php

namespace App\Filament\Widgets;

use App\Filament\Resources;
use App\Models;
use Filament\Widgets\Widget;
use Illuminate\Support\Facades\Auth;

/**
 * The first thing staff see: what is waiting on a person right now,
 * limited to the queues their role can act on.
 */
class NeedsAttention extends Widget
{
    protected static string $view = 'filament.widgets.needs-attention';
    protected static ?int $sort = 0;
    protected int|string|array $columnSpan = 'full';
    protected static ?string $pollingInterval = '60s';

    protected function getViewData(): array
    {
        $user = Auth::user();
        $can = fn (array $roles) => $user?->hasAnyRole($roles) ?? false;

        $items = array_values(array_filter([
            $can(['admin', 'support']) ? [
                'label' => 'Crisis alerts open', 'icon' => 'heroicon-o-lifebuoy', 'tone' => 'rose',
                'count' => Models\CrisisFlag::whereIn('status', ['open', 'in_review'])->count(),
                'url'   => Resources\CrisisFlagResource::getUrl('index'),
            ] : null,
            $can(['admin', 'support']) ? [
                'label' => 'Professionals to verify', 'icon' => 'heroicon-o-identification', 'tone' => 'orange',
                'count' => Models\ProfessionalProfile::whereIn('verification_status', ['pending', 'in_review'])->count(),
                'url'   => Resources\ProfessionalProfileResource::getUrl('index', ['tableFilters' => ['verification_status' => ['value' => 'pending']]]),
            ] : null,
            $can(['admin']) ? [
                'label' => 'Payouts to send', 'icon' => 'heroicon-o-banknotes', 'tone' => 'green',
                'count' => Models\Payout::whereIn('status', ['scheduled', 'processing'])->count(),
                'url'   => Resources\PayoutResource::getUrl('index'),
            ] : null,
            $can(['admin', 'moderator']) ? [
                'label' => 'Community reports', 'icon' => 'heroicon-o-flag', 'tone' => 'amber',
                'count' => Models\CommunityReport::whereIn('status', ['pending', 'in_review'])->count(),
                'url'   => Resources\CommunityReportResource::getUrl('index'),
            ] : null,
            $can(['admin', 'moderator']) ? [
                'label' => 'Reviews reported', 'icon' => 'heroicon-o-star', 'tone' => 'lavender',
                'count' => Models\RatingReview::where('status', 'reported')->count(),
                'url'   => Resources\RatingReviewResource::getUrl('index'),
            ] : null,
            $can(['admin', 'moderator']) ? [
                'label' => 'Live right now', 'icon' => 'heroicon-o-signal', 'tone' => 'aqua',
                'count' => Models\LiveStream::where('status', 'live')->count(),
                'url'   => Resources\LiveStreamResource::getUrl('index'),
            ] : null,
        ]));

        return [
            'items'      => $items,
            'allClear'   => collect($items)->where('tone', '!=', 'aqua')->sum('count') === 0,
        ];
    }
}
