<?php

namespace Tests\Feature\Admin;

use App\Models\User;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/** db:seed runs on every deploy, so it must never add fake people or strip staff roles. */
class DeploySeedingTest extends TestCase
{
    use RefreshDatabase;

    /** As `db:seed --force` does it, without the console confirmation prompt. */
    private function runSeeder(): void
    {
        $this->app->make(DatabaseSeeder::class)->setContainer($this->app)->__invoke();
    }

    public function test_production_seeding_is_safe_to_repeat(): void
    {
        $this->app['env'] = 'production';
        putenv('BOOTSTRAP_ADMIN_EMAIL=founder@akilil.app');
        putenv('BOOTSTRAP_ADMIN_PASSWORD=a-long-real-password');

        $this->runSeeder();

        $this->assertSame(1, User::count(), 'Only the bootstrap admin, no demo people');
        $this->assertTrue(User::where('email', 'founder@akilil.app')->first()->hasRole('admin'));
        $this->assertDatabaseHas('categories', ['slug' => 'psychiatry']);
        $this->assertDatabaseHas('languages', ['code' => 'am']);

        $support = User::factory()->create();
        $support->assignRole('support');

        $this->runSeeder();   // the next deploy

        $this->assertTrue($support->fresh()->hasRole('support'), 'Staff roles survive a redeploy');
        $this->assertSame(2, User::count());

        putenv('BOOTSTRAP_ADMIN_EMAIL');
        putenv('BOOTSTRAP_ADMIN_PASSWORD');
    }
}
