<?php

namespace App\Exceptions;

use RuntimeException;

/**
 * An outside service the request needs (payments, video) is not set up or
 * not answering. Rendered as 503 with the message, never as a crash.
 */
class ServiceUnavailableException extends RuntimeException {}
