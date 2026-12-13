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

    public function test_each_person_gets_slots_on_their_own_clock(): void
    {
        $pro = $this->pro('psychiatry');
        \App\Models\AvailabilitySlotRule::where('user_id', $pro->id)->delete();
        foreach (range(0, 6) as $wd) {
            \App\Models\AvailabilitySlotRule::create([
                'user_id' => $pro->id, 'weekday' => $wd, 'start_time' => '08:00', 'end_time' => '12:00',
                'slot_duration_minutes' => 50, 'buffer_minutes' => 10, 'timezone' => 'Africa/Addis_Ababa',
                'effective_from' => now()->subDay()->toDateString(), 'is_active' => true,
            ]);
        }
        $client = User::factory()->create(['role' => 'user']);
        $date = now()->addDays(3)->toDateString();
        $id = $pro->professionalProfile->id;

        // 8:00 AM in Addis is 5:00 AM in London (UTC+0 in winter).
        $london = $this->actingAs($client)->getJson("/api/professionals/{$id}/available-slots?date={$date}&timezone=%2B00:00")
            ->assertOk()->json('slots.0.start_local');
        $addis = $this->actingAs($client)->getJson("/api/professionals/{$id}/available-slots?date={$date}&timezone=%2B03:00")
            ->assertOk()->json('slots.0.start_local');

        $this->assertStringContainsString('T05:00:00+00:00', $london);
        $this->assertStringContainsString('T08:00:00+03:00', $addis);
    }
}
