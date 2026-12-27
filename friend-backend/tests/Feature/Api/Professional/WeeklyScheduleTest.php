<?php

namespace Tests\Feature\Api\Professional;

use App\Models\Category;
use App\Models\ProfessionalProfile;
use App\Models\User;
use Carbon\CarbonImmutable;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/** What the professional sets on the Schedule page is exactly what clients can book. */
class WeeklyScheduleTest extends TestCase
{
    use RefreshDatabase;

    private User $pro;
    private User $client;
    private CarbonImmutable $monday;

    protected function setUp(): void
    {
        parent::setUp();
        $this->pro = User::factory()->create(['role' => 'professional']);
        $this->client = User::factory()->create(['role' => 'user']);
        ProfessionalProfile::factory()->approved()->create([
            'user_id' => $this->pro->id, 'category_id' => Category::factory()->create()->id,
            'is_accepting_clients' => true, 'hourly_rate_cents' => 0, 'session_duration_minutes' => 50,
        ]);
        $this->monday = CarbonImmutable::now('+03:00')->next(CarbonImmutable::MONDAY)->addWeek();
    }

    private function save(array $hours, array $breaks = [])
    {
        return $this->actingAs($this->pro)->putJson('/api/professional/availability/schedule', [
            'hours' => $hours, 'breaks' => $breaks, 'timezone' => '+03:00',
        ]);
    }

    /** @return list<string> the times a client is offered, e.g. "09:00" */
    private function offered(CarbonImmutable $day, string $tz = '+03:00'): array
    {
        $res = $this->actingAs($this->client)->getJson("/api/professionals/{$this->pro->id}/available-slots?".http_build_query([
            'date' => $day->toDateString(), 'timezone' => $tz,
        ]))->assertOk();

        return array_map(fn ($s) => CarbonImmutable::parse($s['start_at'])->setTimezone('+03:00')->format('H:i'), $res->json('slots'));
    }

    private function book(string $time): int
    {
        [$h, $m] = explode(':', $time);

        return $this->actingAs($this->client)->postJson('/api/appointments', [
            'professional_user_id' => $this->pro->id,
            'scheduled_at' => $this->monday->setTime((int) $h, (int) $m)->toIso8601String(),
            'duration_minutes' => 50,
        ])->status();
    }

    public function test_hours_and_breaks_decide_what_clients_can_book(): void
    {
        $this->save([['day' => 1, 'start' => '09:00', 'end' => '16:00']], [['start' => '12:00', 'end' => '13:00']])
            ->assertOk()
            ->assertExactJson([
                'hours' => [['day' => 1, 'start' => '09:00', 'end' => '16:00']],
                'breaks' => [['start' => '12:00', 'end' => '13:00']],
            ]);

        $this->assertSame(['09:00', '09:30', '10:00', '10:30', '11:00', '13:00', '13:30', '14:00', '14:30', '15:00'], $this->offered($this->monday));
        $this->assertSame([], $this->offered($this->monday->addDay()));

        $this->assertSame(422, $this->book('12:00'));
        $this->assertSame(422, $this->book('11:30'));    // would run into the break
        $this->assertSame(422, $this->book('16:00'));
        $this->assertSame(201, $this->book('13:00'));
    }

    public function test_saving_replaces_the_week(): void
    {
        $this->save([['day' => 1, 'start' => '09:00', 'end' => '16:00'], ['day' => 2, 'start' => '10:00', 'end' => '12:00']]);
        $this->save([['day' => 2, 'start' => '14:00', 'end' => '15:00']])->assertOk();

        $this->assertSame([], $this->offered($this->monday));
        $this->assertSame(['14:00'], $this->offered($this->monday->addDay()));
        $this->save([])->assertOk()->assertExactJson(['hours' => [], 'breaks' => []]);
        $this->assertSame([], $this->offered($this->monday->addDay()));
    }

    public function test_some_hours_off_on_one_date(): void
    {
        $this->save([['day' => 1, 'start' => '09:00', 'end' => '13:00']]);
        $this->actingAs($this->pro)->postJson('/api/professional/availability/blocks', [
            'start_at' => $this->monday->setTime(10, 0)->utc()->toIso8601String(),
            'end_at' => $this->monday->setTime(11, 30)->utc()->toIso8601String(),
        ])->assertCreated();

        $this->assertSame(['09:00', '11:30', '12:00'], $this->offered($this->monday));
        $this->assertSame(['09:00', '11:30', '12:00'], $this->offered($this->monday, '-08:00'));   // client abroad
        $this->assertSame(['09:00', '09:30', '10:00', '10:30', '11:00', '11:30', '12:00'], $this->offered($this->monday->addWeek()));
        $this->assertSame(422, $this->book('10:00'));
    }

    public function test_someone_open_now_can_be_booked_within_a_quarter_hour(): void
    {
        $this->save([['day' => 1, 'start' => '09:00', 'end' => '16:00']]);
        // 10:02: used to offer 11:00 as the first time.
        $this->travelTo($this->monday->setTime(10, 2));

        $this->assertSame(['10:15', '10:30', '11:00'], array_slice($this->offered($this->monday), 0, 3));
        $this->assertSame(201, $this->book('10:15'));
        // 10:15–11:05 is taken; the professional's rest after it is kept.
        $first = $this->offered($this->monday)[0];
        $this->assertSame('11:30', $first);
        $this->assertSame(422, $this->book('11:06'));
        $this->assertSame(201, $this->book($first));

        $this->travelTo($this->monday->setTime(15, 5));
        $this->assertSame([], $this->offered($this->monday));   // 15:15 would end after 16:00
    }

    public function test_old_overlapping_rules_read_as_one(): void
    {
        foreach ([['16:10', '17:00'], ['16:20', '17:30'], ['19:00', '20:00']] as [$a, $b]) {
            $this->pro->availabilitySlotRules()->create([
                'weekday' => 2, 'start_time' => $a, 'end_time' => $b, 'slot_duration_minutes' => 45,
                'buffer_minutes' => 0, 'timezone' => '+03:00', 'is_active' => true,
            ]);
        }
        $this->actingAs($this->pro)->getJson('/api/professional/availability/schedule')->assertOk()->assertExactJson([
            'hours' => [['day' => 2, 'start' => '16:10', 'end' => '20:00']],
            'breaks' => [['start' => '17:30', 'end' => '19:00']],
        ]);
    }

    public function test_bad_input_changes_nothing(): void
    {
        $this->save([['day' => 1, 'start' => '09:00', 'end' => '10:00']])->assertOk();
        $this->save([['day' => 1, 'start' => '18:00', 'end' => '09:00']])->assertStatus(422);
        $this->assertSame(['09:00'], $this->offered($this->monday));
        $this->actingAs($this->client)->putJson('/api/professional/availability/schedule', ['hours' => [], 'breaks' => [], 'timezone' => 'UTC'])->assertForbidden();
    }
}
