<?php

namespace Tests\Feature\Api\Wellness;

use App\Models\Screening;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class ScreeningTest extends TestCase
{
    use RefreshDatabase;

    public function test_both_tests_can_be_taken_again_and_again_and_every_result_is_kept(): void
    {
        $me = User::factory()->create();
        $this->actingAs($me);

        foreach ([1, 2, 3] as $answer) {
            $this->postJson('/api/screenings', ['type' => 'gad7', 'answers' => array_fill(0, 7, $answer)])
                ->assertCreated()->assertJsonPath('score', 7 * $answer)->assertJsonPath('max', 21);
        }
        $this->postJson('/api/screenings', ['type' => 'phq9', 'answers' => [2, 2, 2, 2, 2, 2, 2, 1, 0]])
            ->assertCreated()->assertJsonPath('severity', 'moderately_severe');

        $this->getJson('/api/screenings')->assertOk()->assertJsonCount(4, 'data')->assertJsonPath('data.0.type', 'phq9');
        $this->getJson('/api/screenings?type=gad7')->assertOk()->assertJsonCount(3, 'data')
            ->assertJsonPath('data.0.score', 21)->assertJsonPath('data.0.severity', 'severe')
            ->assertJsonMissingPath('data.0.answers');
        // Health data is not readable in the database.
        $this->assertNotEquals('21', DB::table('screenings')->where('type', 'gad7')->orderByDesc('id')->value('score'));
    }

    public function test_results_are_private_checked_and_never_saved_twice(): void
    {
        [$me, $other] = User::factory()->count(2)->create();
        $this->actingAs($me);
        $this->postJson('/api/screenings', ['type' => 'gad7', 'answers' => [1, 2]])->assertStatus(422);
        $this->postJson('/api/screenings', ['type' => 'phq9', 'answers' => array_fill(0, 9, 4)])->assertStatus(422);
        $this->postJson('/api/screenings', ['type' => 'iq', 'answers' => [1]])->assertStatus(422);

        // An old result from the phone, sent twice.
        $old = ['type' => 'gad7', 'score' => 12, 'taken_at' => '2026-12-01', 'client_uuid' => (string) \Str::uuid()];
        $id = $this->postJson('/api/screenings', $old)->assertCreated()->json('id');
        $this->postJson('/api/screenings', $old)->assertCreated()->assertJsonPath('id', $id);
        $this->assertSame(1, Screening::count());

        $this->actingAs($other);
        $this->getJson('/api/screenings')->assertOk()->assertJsonCount(0, 'data');
        $this->deleteJson("/api/screenings/{$id}")->assertNotFound();
        $this->actingAs($me)->deleteJson("/api/screenings/{$id}")->assertOk();
    }
}
