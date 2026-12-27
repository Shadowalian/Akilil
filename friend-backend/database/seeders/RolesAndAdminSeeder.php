<?php

namespace Database\Seeders;

use App\Models\User;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Hash;
use Spatie\Permission\Models\Role;

/**
 * Seeds the Spatie roles used by Akilil's RBAC layer, plus a default
 * admin user. Tasks 6+ adds per-resource abilities.
 *
 * Roles (single source of truth — see ARCHITECTURE.md §Roles):
 *   - admin     : full panel access, including financial + crisis flags
 *   - support   : can view user data, sessions metadata; no destructive ops
 *   - moderator : community/content moderation only
 *
 * Run with: `php artisan db:seed --class=RolesAndAdminSeeder`
 */
class RolesAndAdminSeeder extends Seeder
{
    /**
     * Safe to run on every deploy: it never removes a role or touches an
     * existing account. The first admin is created only when there is no
     * admin at all, and in production only from explicit env values.
     */
    public function run(): void
    {
        foreach (['admin', 'support', 'moderator'] as $name) {
            Role::firstOrCreate(['name' => $name, 'guard_name' => 'web']);
        }

        if (User::role('admin')->exists()) {
            return;
        }

        $email = config('akilil.admin.bootstrap_email');
        $password = config('akilil.admin.bootstrap_password');

        if (app()->environment('production') && (! $email || ! $password || strlen($password) < 12)) {
            $this->command?->warn('No admin yet. Set BOOTSTRAP_ADMIN_EMAIL and a BOOTSTRAP_ADMIN_PASSWORD of 12+ characters, then run db:seed again.');

            return;
        }

        $email = $email ?: 'admin@akilil.app';
        $password = $password ?: 'changeme-9k2x';

        $admin = User::firstOrCreate(
            ['email' => $email],
            ['name' => 'Akilil Admin', 'password' => Hash::make($password), 'email_verified_at' => now()],
        );
        $admin->assignRole('admin');

        // The panel makes them turn on two-step sign-in before anything else.
        $this->command?->info("Bootstrapped admin {$email}. Sign in and set up two-step sign-in, then change the password.");
    }
}
