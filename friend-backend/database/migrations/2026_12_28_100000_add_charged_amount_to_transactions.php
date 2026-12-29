<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/** What the payment provider charged, when a card pays in another currency than the wallet's. */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('transactions', function (Blueprint $table) {
            $table->bigInteger('charged_cents')->nullable()->after('currency');
            $table->char('charged_currency', 3)->nullable()->after('charged_cents');
        });
    }

    public function down(): void
    {
        Schema::table('transactions', fn (Blueprint $table) => $table->dropColumn(['charged_cents', 'charged_currency']));
    }
};
