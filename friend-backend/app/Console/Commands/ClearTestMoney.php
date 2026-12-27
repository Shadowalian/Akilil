<?php

namespace App\Console\Commands;

use App\Services\Payments\TestMoney;
use Illuminate\Console\Command;

class ClearTestMoney extends Command
{
    protected $signature = 'akilil:clear-test-money {--force : Do not ask}';

    protected $description = 'Empty every wallet and earning left from test mode. Run once, just before going live.';

    public function handle(): int
    {
        if (TestMoney::realMoneyExists()) {
            $this->error('Real payments exist. Nothing was changed.');

            return self::FAILURE;
        }
        if (! $this->option('force') && ! $this->confirm('Set every wallet, earning and payout to zero?')) {
            return self::FAILURE;
        }
        TestMoney::clear();
        $this->info('Test money is gone. You can switch PAYMENTS_MODE to live.');

        return self::SUCCESS;
    }
}
