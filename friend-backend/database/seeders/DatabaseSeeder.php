<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;

/**
 * Default `php artisan db:seed` entry point. Runs on every deploy.
 *
 * Production gets only what the platform needs to work (staff roles, the
 * first admin, pillars, specialties, languages, gifts), all idempotent.
 * The demo dataset (fake people, wallets, chats) is for local and QA only.
 */
class DatabaseSeeder extends Seeder
{
    public function run(): void
    {
        $this->call(RolesAndAdminSeeder::class);

        $demo = ! app()->environment('production')
            && (app()->environment(['local', 'testing']) || env('AKILIL_SEED_DEMO') === '1');
        if ($demo) {
            $this->call(DemoDataSeeder::class);
        }

        // After the demo seeder, which resets the pillar list.
        $this->call(CatalogSeeder::class);
    }
}