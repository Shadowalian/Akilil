<?php

namespace Tests\Feature\Api;

use App\Models\User;
use Database\Seeders\CatalogSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Support\BuildsWorld;
use Tests\TestCase;

/** Client feedback: search by name, a price ceiling, and video that says why it cannot start. */
class FeedbackRoundTest extends TestCase
{
    use BuildsWorld, RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(CatalogSeeder::class);
    }

    public function test_search_finds_a_professional_by_name_across_pillars(): void
    {
        $pro = $this->pro('spiritual-psychiatry');
        $pro->update(['name' => 'Abba Yohannes Kidane']);
        $this->pro('psychiatry');
        $client = User::factory()->create(['role' => 'user']);

        $this->actingAs($client)->getJson('/api/professionals?q=yohannes')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.display_name', 'Abba Yohannes Kidane')
            ->assertJsonStructure(['data' => [['specialties', 'languages']]]);
    }

    public function test_a_professional_cannot_price_above_the_ceiling(): void
    {
        config(['akilil.pricing.max_session_cents' => 300000]);
        $pro = $this->pro('psychiatry');

        $this->actingAs($pro)->putJson('/api/me/professional-profile', ['hourly_rate_cents' => 500000])
            ->assertStatus(422)->assertJsonValidationErrors('hourly_rate_cents');
        $this->actingAs($pro)->putJson('/api/me/professional-profile', ['hourly_rate_cents' => 250000])
            ->assertOk();
        $this->getJson('/api/platform-status')->assertJsonPath('max_session_cents', 300000);
    }

    public function test_live_without_a_video_server_explains_instead_of_failing(): void
    {
        config(['jitsi.base_url' => null]);
        $guide = $this->pro('spiritual-psychiatry');
        $id = $this->actingAs($guide)->postJson('/api/live-streams', ['title' => 'Evening'])->assertCreated()->json('stream.id');

        $this->actingAs($guide)->postJson("/api/live-streams/{$id}/start")
            ->assertStatus(503)
            ->assertJson(['message' => 'Video calls are not set up yet. Please contact Akilil support.']);
    }
}
