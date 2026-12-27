<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/** Who came to a session, so one nobody "ended" can be settled; plus indexes for the busiest lists. */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('call_sessions', function (Blueprint $table) {
            $table->timestamp('host_joined_at')->nullable()->after('started_at');
            $table->timestamp('client_joined_at')->nullable()->after('host_joined_at');
        });
        Schema::table('live_stream_events', fn (Blueprint $table) => $table->index(['live_stream_id', 'removed_at'], 'live_event_removed_idx'));
        Schema::table('messages', fn (Blueprint $table) => $table->index(['conversation_id', 'id'], 'msgs_conv_id_idx'));
        Schema::table('appointments', function (Blueprint $table) {
            $table->index(['status', 'scheduled_at'], 'appt_status_at_idx');
            $table->index(['professional_user_id', 'scheduled_at'], 'appt_pro_at_idx');
        });
    }

    public function down(): void
    {
        Schema::table('appointments', function (Blueprint $table) {
            $table->dropIndex('appt_status_at_idx');
            $table->dropIndex('appt_pro_at_idx');
        });
        Schema::table('live_stream_events', fn (Blueprint $table) => $table->dropIndex('live_event_removed_idx'));
        Schema::table('messages', fn (Blueprint $table) => $table->dropIndex('msgs_conv_id_idx'));
        Schema::table('call_sessions', fn (Blueprint $table) => $table->dropColumn(['host_joined_at', 'client_joined_at']));
    }
};
