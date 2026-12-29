<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Schema;

class PlatformSetting extends Model
{
    protected $primaryKey = 'key';
    public $incrementing = false;
    protected $keyType = 'string';
    protected $fillable = ['key', 'value', 'updated_by'];
    protected $casts = ['value' => 'json'];

    private const CACHE_KEY = 'akilil.platform_settings';

    /**
     * The settings the panel exposes, keyed by config path, with the type
     * and bounds used for validation. Anything else is ignored.
     */
    public const EDITABLE = [
        'akilil.fees.session_percent'       => ['float', 0, 60],
        'akilil.fees.group_percent'         => ['float', 0, 60],
        'akilil.fees.gift_percent'          => ['float', 0, 80],
        'akilil.cooking.min_lead_hours'     => ['int', 0, 168],
        'akilil.pricing.max_session_cents'    => ['int', 10000, 10000000],
        'akilil.pricing.max_group_seat_cents' => ['int', 0, 10000000],
        'akilil.cards.birr_cents_per_usd'     => ['int', 0, 10000000],
        'akilil.live.viewer_min_age'        => ['int', 13, 21],
        'akilil.gifts.min_age'              => ['int', 13, 21],
        'akilil.teen_login_min_age'         => ['int', 10, 17],
        'akilil.notice.enabled'             => ['bool', null, null],
        'akilil.notice.text'                => ['string', 0, 280],
        'akilil.registrations_open'         => ['bool', null, null],
        'akilil.professional_signups_open'  => ['bool', null, null],
    ];

    /** Push stored values into config. Called once per request at boot. */
    public static function applyToConfig(): void
    {
        try {
            $values = Cache::remember(self::CACHE_KEY, 300, function () {
                if (! Schema::hasTable('platform_settings')) {
                    return [];
                }
                return static::query()->pluck('value', 'key')->all();
            });
        } catch (\Throwable) {
            return;   // no database yet (fresh install, build step)
        }

        foreach ($values as $key => $value) {
            if (array_key_exists($key, self::EDITABLE)) {
                config([$key => $value]);
            }
        }
    }

    public static function put(string $key, mixed $value, ?int $by = null): void
    {
        if (! array_key_exists($key, self::EDITABLE)) {
            throw new \InvalidArgumentException("Unknown setting {$key}");
        }
        [$type] = self::EDITABLE[$key];
        $value = match ($type) {
            'int'    => (int) $value,
            'float'  => (float) $value,
            'bool'   => (bool) $value,
            default  => (string) $value,
        };
        static::updateOrCreate(['key' => $key], ['value' => $value, 'updated_by' => $by]);
        config([$key => $value]);
        Cache::forget(self::CACHE_KEY);
    }
}
