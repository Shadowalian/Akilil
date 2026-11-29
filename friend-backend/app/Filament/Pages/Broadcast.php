<?php

namespace App\Filament\Pages;

use App\Filament\Concerns\StaffAccess;
use App\Jobs\SendBroadcastJob;
use App\Models\AuditLog;
use Filament\Forms;
use Filament\Forms\Concerns\InteractsWithForms;
use Filament\Forms\Contracts\HasForms;
use Filament\Forms\Form;
use Filament\Notifications\Notification;
use Filament\Pages\Page;
use Illuminate\Support\Facades\Auth;

/** Send one message to a whole audience: in the app and by email. */
class Broadcast extends Page implements HasForms
{
    use InteractsWithForms, StaffAccess;

    protected static ?string $navigationIcon = 'heroicon-o-megaphone';
    protected static ?string $navigationGroup = 'Platform';
    protected static ?string $navigationLabel = 'Message everyone';
    protected static ?string $title = 'Send a message to everyone';
    protected static ?int $navigationSort = 20;
    protected static string $view = 'filament.pages.broadcast';

    public ?array $data = [];

    public static function canAccess(): bool
    {
        return static::isAdmin();
    }

    public function mount(): void
    {
        $this->form->fill(['audience' => 'clients']);
    }

    public function form(Form $form): Form
    {
        return $form->statePath('data')->schema([
            Forms\Components\Section::make()->schema([
                Forms\Components\Radio::make('audience')->required()->live()
                    ->options(SendBroadcastJob::AUDIENCES)
                    ->descriptions(collect(SendBroadcastJob::AUDIENCES)
                        ->map(fn ($label, $key) => number_format(SendBroadcastJob::query($key)->count()).' people')->all()),
                Forms\Components\TextInput::make('subject')->required()->maxLength(120),
                Forms\Components\Textarea::make('body')->label('Message')->required()->rows(6)->maxLength(2000),
            ]),
        ]);
    }

    public function send(): void
    {
        $data = $this->form->getState();
        $count = SendBroadcastJob::query($data['audience'])->count();
        SendBroadcastJob::dispatch($data['audience'], $data['subject'], $data['body']);
        AuditLog::create([
            'admin_id' => Auth::id(), 'action' => 'broadcast:'.$data['audience'],
            'subject_type' => self::class, 'subject_id' => 0,
            'after' => ['subject' => $data['subject'], 'recipients' => $count],
            'ip_address' => request()->ip(), 'route' => request()->path(),
        ]);
        $this->form->fill(['audience' => $data['audience']]);
        Notification::make()->title('Sending to '.number_format($count).' people')
            ->body('Messages go out in the background over the next few minutes.')->success()->send();
    }
}
