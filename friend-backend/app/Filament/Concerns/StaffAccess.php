<?php

namespace App\Filament\Concerns;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Facades\Auth;

/**
 * Who on the Akilil team can open a part of the admin panel.
 *
 *   admin      everything, including money, settings and staff
 *   support    people, bookings, care and safety
 *   moderator  community, live, reviews and recipes
 *
 * A resource lists the roles that may read it ($staffRoles) and, where
 * narrower, the roles that may change it ($editorRoles).
 */
trait StaffAccess
{
    public static function staffCan(array $roles): bool
    {
        $user = Auth::user();

        return $user !== null && method_exists($user, 'hasAnyRole') && $user->hasAnyRole($roles);
    }

    public static function isAdmin(): bool
    {
        return static::staffCan(['admin']);
    }

    protected static function readers(): array
    {
        return property_exists(static::class, 'staffRoles') ? static::$staffRoles : ['admin'];
    }

    protected static function editors(): array
    {
        return property_exists(static::class, 'editorRoles') ? static::$editorRoles : static::readers();
    }

    public static function canViewAny(): bool
    {
        return static::staffCan(static::readers());
    }

    public static function canView(Model $record): bool
    {
        return static::staffCan(static::readers());
    }

    public static function canCreate(): bool
    {
        return static::staffCan(static::editors());
    }

    public static function canEdit(Model $record): bool
    {
        return static::staffCan(static::editors());
    }

    public static function canDelete(Model $record): bool
    {
        return static::staffCan(['admin']);
    }

    public static function canDeleteAny(): bool
    {
        return static::staffCan(['admin']);
    }

    public static function canForceDelete(Model $record): bool
    {
        return false;
    }

    public static function canForceDeleteAny(): bool
    {
        return false;
    }
}
