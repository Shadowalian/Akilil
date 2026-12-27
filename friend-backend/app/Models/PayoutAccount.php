<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class PayoutAccount extends Model
{
    protected $fillable = ['user_id', 'bank_slug', 'bank_name', 'account_name', 'account_number'];

    protected $hidden = ['account_number'];

    protected function casts(): array
    {
        return ['account_number' => 'encrypted'];
    }

    public function masked(): string
    {
        return '•••• '.substr($this->account_number, -4);
    }
}
