<?php

namespace App\Services\Payments;

/** What the provider itself says happened to a checkout. */
final class VerifiedPayment
{
    public const SUCCEEDED = 'succeeded';
    public const PENDING = 'pending';
    public const FAILED = 'failed';

    public function __construct(
        public readonly string $status,
        public readonly int $amountCents = 0,
        public readonly string $currency = '',
        /** Small, non-personal details kept on the transaction. */
        public readonly array $details = [],
    ) {}
}
