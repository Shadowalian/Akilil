<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/** Where a professional's earnings are sent, and where each payout went. */
return new class extends Migration {
    public function up(): void
    {
        Schema::create('payout_accounts', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->unique()->constrained('users')->cascadeOnDelete();
            $table->string('bank_slug', 64);
            $table->string('bank_name', 120);
            $table->string('account_name', 120);
            $table->text('account_number');   // encrypted
            $table->timestamps();
        });
        Schema::table('payouts', function (Blueprint $table) {
            $table->string('destination', 191)->nullable();   // "telebirr •••• 1234"
        });
    }

    public function down(): void
    {
        Schema::table('payouts', fn (Blueprint $table) => $table->dropColumn('destination'));
        Schema::dropIfExists('payout_accounts');
    }
};
