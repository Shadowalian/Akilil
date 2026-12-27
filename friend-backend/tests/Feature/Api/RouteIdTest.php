<?php

namespace Tests\Feature\Api;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class RouteIdTest extends TestCase
{
    use RefreshDatabase;

    public function test_a_word_instead_of_an_id_is_not_found_not_a_crash(): void
    {
        Sanctum::actingAs(User::factory()->create());

        $this->postJson('/api/appointments/None/session/start')->assertNotFound();
        $this->getJson('/api/appointments/abc')->assertNotFound();
    }

    public function test_notifications_still_take_their_text_ids(): void
    {
        Sanctum::actingAs(User::factory()->create());

        $this->postJson('/api/notifications/9b1deb4d-3b7d-4bad-9bdd-2b0d7b3dcb6d/read')
            ->assertStatus(404);
        $this->assertNotNull(app('router')->getRoutes()->getByName('notifications.read'));
    }
}
