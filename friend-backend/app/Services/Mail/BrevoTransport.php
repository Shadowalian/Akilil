<?php

namespace App\Services\Mail;

use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;
use Symfony\Component\Mailer\Exception\TransportException;
use Symfony\Component\Mailer\SentMessage;
use Symfony\Component\Mailer\Transport\AbstractTransport;
use Symfony\Component\Mime\Address;
use Symfony\Component\Mime\MessageConverter;

/** Sends through Brevo's web API with an API key (xkeysib-…), no SMTP login needed. */
class BrevoTransport extends AbstractTransport
{
    public function __construct(#[\SensitiveParameter] private readonly string $key)
    {
        parent::__construct();
    }

    protected function doSend(SentMessage $message): void
    {
        $email = MessageConverter::toEmail($message->getOriginalMessage());
        $people = fn (array $list) => array_map(fn (Address $a) => array_filter([
            'email' => $a->getAddress(), 'name' => $a->getName(),
        ]), $list);

        try {
            // IPv4 only: Brevo approves servers by address, and this keeps it to one.
            $response = Http::withHeaders(['api-key' => $this->key])->acceptJson()->timeout(15)
                ->withOptions(['force_ip_resolve' => 'v4'])
                ->post('https://api.brevo.com/v3/smtp/email', array_filter([
                    'sender'      => $people($email->getFrom())[0] ?? null,
                    'to'          => $people($email->getTo()),
                    'cc'          => $people($email->getCc()),
                    'bcc'         => $people($email->getBcc()),
                    'replyTo'     => $people($email->getReplyTo())[0] ?? null,
                    'subject'     => $email->getSubject(),
                    'htmlContent' => $email->getHtmlBody(),
                    'textContent' => $email->getTextBody(),
                    'attachment'  => array_map(fn ($part) => [
                        'name' => $part->getFilename() ?: 'file', 'content' => base64_encode($part->getBody()),
                    ], $email->getAttachments()),
                ]));
        } catch (ConnectionException $e) {
            throw new TransportException('Brevo is unreachable.', 0, $e);
        }

        if (! $response->successful()) {
            throw new TransportException("Brevo refused the email ({$response->status()}): ".$response->json('message', 'no reason given'));
        }
        $message->setMessageId((string) $response->json('messageId', $message->getMessageId()));
    }

    public function __toString(): string
    {
        return 'brevo';
    }
}
