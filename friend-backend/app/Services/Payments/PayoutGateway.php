<?php

namespace App\Services\Payments;

/** A payment gateway that can also send money out, to a bank or mobile wallet. */
interface PayoutGateway
{
    /**
     * Where money can be sent.
     *
     * @return list<array{slug:string, name:string, type:string}>  type is 'bank' or 'mobile_money'
     */
    public function banks(string $currency): array;

    /**
     * Send money. Throws PayoutRefused when the provider certainly did not
     * take it, and GatewayException when we cannot know (check() later).
     *
     * @param  array{bank_slug:string, bank_name:string, account_name:string, account_number:string}  $account
     */
    public function payout(string $reference, int $amountCents, string $currency, array $account): PayoutState;

    /** What happened to a payout we asked for, by our own reference. */
    public function checkPayout(string $reference): PayoutState;
}
