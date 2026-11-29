@php
    $tones = [
        'rose'     => ['#FFE4E6', '#E11D48'],
        'orange'   => ['#FFEDD5', '#CC4A0A'],
        'green'    => ['#DCFCE7', '#15803D'],
        'amber'    => ['#FEF3C7', '#92400E'],
        'lavender' => ['#EDE7FC', '#5B3FB8'],
        'aqua'     => ['#D9F6F9', '#0E7C8C'],
    ];
@endphp
<x-filament-widgets::widget>
    <div style="margin:-8px 0 14px">
        <div class="ak-allclear">
            @if ($allClear)
                <x-filament::icon icon="heroicon-m-check-circle" style="width:18px;height:18px;color:#16A34A" />
                Nothing is waiting on you right now.
            @else
                Here is what needs a person today.
            @endif
        </div>
    </div>
    <div class="ak-attention">
        @foreach ($items as $item)
            @php([$bg, $fg] = $tones[$item['tone']])
            <a href="{{ $item['url'] }}" class="{{ $item['count'] === 0 ? 'ak-zero' : '' }}">
                <span class="ak-dot" style="background:{{ $bg }};color:{{ $fg }}">
                    <x-filament::icon :icon="$item['icon']" />
                </span>
                <span>
                    <div class="ak-count">{{ number_format($item['count']) }}</div>
                    <div class="ak-label">{{ $item['label'] }}</div>
                </span>
            </a>
        @endforeach
    </div>
</x-filament-widgets::widget>
