<x-filament-panels::page>
    <form wire:submit="send" class="space-y-6">
        {{ $this->form }}
        <div class="flex items-center gap-3">
            <x-filament::button type="submit" icon="heroicon-m-paper-airplane"
                wire:confirm="Send this message to everyone in the selected audience?">
                Send message
            </x-filament::button>
            <span class="text-sm text-gray-500">Arrives in the app and by email. It cannot be recalled.</span>
        </div>
    </form>
</x-filament-panels::page>
