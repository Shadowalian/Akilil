<?php

namespace App\Services\Payments;

enum PayoutState
{
    case Sent;
    case Pending;
    case Failed;
    /** The provider has never heard of this payout. */
    case Unknown;
}
