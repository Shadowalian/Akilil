<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/** Hosts invite people into private groups; a broadcast knows when its host was last there. */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('therapy_group_members', function (Blueprint $table) {
            $table->string('status', 20)->default('active')->change();
        });
        Schema::table('therapy_groups', function (Blueprint $table) {
            $table->boolean('is_open')->default(false)->change();
        });
        Schema::table('live_streams', function (Blueprint $table) {
            $table->timestamp('host_seen_at')->nullable()->after('ended_at');
        });
    }

    public function down(): void
    {
        Schema::table('live_streams', fn (Blueprint $table) => $table->dropColumn('host_seen_at'));
        Schema::table('therapy_groups', fn (Blueprint $table) => $table->boolean('is_open')->default(true)->change());
        DB::table('therapy_group_members')->where('status', 'invited')->update(['status' => 'left']);
        Schema::table('therapy_group_members', fn (Blueprint $table) => $table->enum('status', ['active', 'left'])->default('active')->change());
    }
};
