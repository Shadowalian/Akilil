<?php

namespace Tests\Feature\Admin;

use Filament\Facades\Filament;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Support\SeedsAdminWorld;
use Tests\TestCase;

/** Every admin page opens, with data on it, for the roles allowed to see it. */
class AdminPanelSmokeTest extends TestCase
{
    use RefreshDatabase, SeedsAdminWorld;

    public function test_every_resource_page_renders_for_an_admin(): void
    {
        $admin = $this->staff('admin');
        $this->actingAs($admin);
        $this->seedWorld();   // as the admin, so the audit log has rows too

        $this->get('/admin')->assertOk();

        foreach (Filament::getPanel('admin')->getResources() as $resource) {
            $index = $resource::getUrl('index');
            $this->get($index)->assertOk();

            $record = $resource::getEloquentQuery()->first();
            $this->assertNotNull($record, "No seeded row for {$resource}");
            foreach (['view', 'edit'] as $page) {
                if ($resource::hasPage($page) && ($page !== 'edit' || $resource::canEdit($record))) {
                    $this->get($resource::getUrl($page, ['record' => $record]))->assertOk();
                }
            }
        }

        foreach (Filament::getPanel('admin')->getPages() as $page) {
            if ($page::canAccess()) {
                $this->get($page::getUrl())->assertOk();
            }
        }
    }

    public function test_a_moderator_only_sees_community_and_live(): void
    {
        $this->seedWorld();

        $this->actingAs($this->staff('moderator'));
        $this->get('/admin/community-posts')->assertOk();
        $this->get('/admin/live-streams')->assertOk();
        $this->get('/admin/payouts')->assertForbidden();
        $this->get('/admin/users')->assertForbidden();
        $this->get('/admin/session-notes')->assertForbidden();
        $this->get('/admin/platform-settings')->assertForbidden();
    }

    public function test_support_sees_people_and_care_but_not_money(): void
    {
        $this->seedWorld();

        $this->actingAs($this->staff('support'));
        $this->get('/admin/users')->assertOk();
        $this->get('/admin/appointments')->assertOk();
        $this->get('/admin/crisis-flags')->assertOk();
        $this->get('/admin/payouts')->assertForbidden();
        $this->get('/admin/transactions')->assertForbidden();
        $this->get('/admin/community-posts')->assertForbidden();
    }
}
