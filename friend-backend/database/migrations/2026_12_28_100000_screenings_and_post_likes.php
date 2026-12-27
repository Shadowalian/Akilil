<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/** Every anxiety and depression check a person takes, and hearts on circle posts. */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('screenings', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->uuid('client_uuid')->nullable();
            $table->string('type', 16);          // gad7 | phq9
            $table->text('score');               // encrypted, like the answers: health data
            $table->text('answers')->nullable(); // null for results brought over from an older app
            $table->timestamp('taken_at');
            $table->timestamps();
            $table->unique(['user_id', 'client_uuid']);
            $table->index(['user_id', 'type', 'taken_at']);
        });

        Schema::create('community_post_likes', function (Blueprint $table) {
            $table->id();
            $table->foreignId('post_id')->constrained('community_posts')->cascadeOnDelete();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->timestamp('created_at')->nullable();
            $table->unique(['post_id', 'user_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('community_post_likes');
        Schema::dropIfExists('screenings');
    }
};
