<?php

namespace App\Services\Payments;

/** The provider turned the payout down, so no money left. Safe to undo. */
class PayoutRefused extends GatewayException {}
