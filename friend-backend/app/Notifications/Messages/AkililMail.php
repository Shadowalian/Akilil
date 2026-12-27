<?php

namespace App\Notifications\Messages;

use Illuminate\Notifications\Messages\MailMessage;

/**
 * Every email Akilil sends: the city at the top, a headline, one card with
 * the thing that matters, one button. Drawn by emails/notice.blade.php.
 *
 * Use it like MailMessage. Lines are plain text and are escaped.
 */
class AkililMail extends MailMessage
{
    public $markdown = null;

    public $view = ['emails.notice', 'emails.notice-text'];

    /** @param object|null $reader whose first name opens the email */
    public function __construct(?object $reader = null)
    {
        $first = strtok(trim((string) ($reader->name ?? '')), ' ');
        $this->greeting = $first ? __('Hello :name,', ['name' => $first]) : __('Hello,');
        $this->viewData = [
            'title' => null, 'scene' => 'dusk', 'card' => null, 'facts' => [],
            'code' => null, 'note' => null, 'aside' => null, 'site' => self::site(),
        ];
    }

    public static function site(string $path = ''): string
    {
        return rtrim((string) config('app.url'), '/').$path;
    }

    public function title(string $title): static
    {
        return $this->put('title', $title);
    }

    /** The light over the city: dawn, day, dusk or night. */
    public function scene(string $light): static
    {
        return $this->put('scene', $light);
    }

    /** The one thing to notice, in large type: an amount, a time. */
    public function card(string $label, string $value, ?string $below = null): static
    {
        return $this->put('card', compact('label', 'value', 'below'));
    }

    /** A session time from SessionTime, with the hour in large type. */
    public function at(string $when): static
    {
        [$day, $time] = array_pad(explode(', ', $when, 2), 2, null);
        if ($time === null) {
            return $this;
        }
        [$hour, $zone] = array_pad(explode(' (', $time, 2), 2, null);

        return $this->card($day, $hour, $zone ? rtrim($zone, ')') : null);
    }

    /** @param array<string, string|null> $facts */
    public function facts(array $facts): static
    {
        return $this->put('facts', array_filter($facts));
    }

    public function code(string $label, string $code): static
    {
        return $this->put('code', compact('label', 'code'));
    }

    /** Small print under the button. */
    public function note(string $note): static
    {
        return $this->put('note', $note);
    }

    /** A quiet question and answer at the end. */
    public function aside(string $question, string $answer): static
    {
        return $this->put('aside', compact('question', 'answer'));
    }

    /** Laravel joins lines into one; what the team writes keeps its paragraphs. */
    protected function formatLine($line)
    {
        return is_string($line) ? trim($line) : parent::formatLine($line);
    }

    private function put(string $key, mixed $value): static
    {
        $this->viewData[$key] = $value;

        return $this;
    }
}
