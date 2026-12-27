<?php

namespace App\Models;

use Laravel\Sanctum\PersonalAccessToken;

/**
 * Sign-in token. "Last used" is written every five minutes instead of on
 * every request, so thousands of open apps don't mean thousands of writes.
 */
class ApiToken extends PersonalAccessToken
{
    protected $table = 'personal_access_tokens';

    public function save(array $options = []): bool
    {
        $before = $this->exists && array_keys($this->getDirty()) === ['last_used_at'] ? $this->getOriginal('last_used_at') : null;

        return $before?->gt(now()->subMinutes(5)) ? true : parent::save($options);
    }
}
