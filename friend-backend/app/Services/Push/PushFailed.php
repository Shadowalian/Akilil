<?php

namespace App\Services\Push;

/** Firebase could not take the message right now; worth trying again. */
class PushFailed extends \RuntimeException {}
