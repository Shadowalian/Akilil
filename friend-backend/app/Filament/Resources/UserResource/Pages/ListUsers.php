<?php

namespace App\Filament\Resources\UserResource\Pages;

use App\Filament\Resources\UserResource;
use App\Models\User;
use App\Services\AdminOperations;
use Filament\Actions;
use Filament\Forms;
use Filament\Notifications\Notification;
use Filament\Resources\Components\Tab;
use Filament\Resources\Pages\ListRecords;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Facades\Password;
use Illuminate\Support\Str;

class ListUsers extends ListRecords
{
    protected static string $resource = UserResource::class;

    public function getTabs(): array
    {
        return [
            'all'           => Tab::make('All'),
            'clients'       => Tab::make('Clients')
                ->modifyQueryUsing(fn (Builder $query) => $query->where('role', 'user')->whereDoesntHave('roles')),
            'professionals' => Tab::make('Professionals')
                ->modifyQueryUsing(fn (Builder $query) => $query->where('role', 'professional')),
            'staff'         => Tab::make('Staff')
                ->modifyQueryUsing(fn (Builder $query) => $query->whereHas('roles')),
            'suspended'     => Tab::make('Suspended')
                ->modifyQueryUsing(fn (Builder $query) => $query->whereNotNull('deleted_at')->whereNull('account_deleted_at'))
                ->badge(fn () => User::onlyTrashed()->whereNull('account_deleted_at')->count() ?: null)
                ->badgeColor('danger'),
        ];
    }

    protected function getHeaderActions(): array
    {
        return [
            Actions\Action::make('add_staff')
                ->label('Add staff member')
                ->icon('heroicon-o-user-plus')
                ->visible(fn () => UserResource::isAdmin())
                ->form([
                    Forms\Components\TextInput::make('name')->required()->maxLength(191),
                    Forms\Components\TextInput::make('email')->email()->required()->maxLength(191)->unique('users', 'email'),
                    Forms\Components\CheckboxList::make('roles')->required()
                        ->options(['admin' => 'Admin', 'support' => 'Support', 'moderator' => 'Moderator']),
                ])
                ->action(function (array $data) {
                    $user = User::create([
                        'name'     => $data['name'],
                        'email'    => strtolower($data['email']),
                        'password' => Str::password(32),
                        'role'     => 'user',
                    ]);
                    app(AdminOperations::class)->setStaffRoles($user, $data['roles']);
                    // They choose their own password from the emailed link,
                    // then must turn on two-step sign-in before the panel opens.
                    Password::sendResetLink(['email' => $user->email]);
                    Notification::make()->title('Staff member added')
                        ->body('They have been emailed a link to set their password.')->success()->send();
                }),
        ];
    }
}
