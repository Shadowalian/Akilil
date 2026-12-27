<?php

namespace App\Services\Push;

use Firebase\JWT\JWT;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;

/**
 * Firebase Cloud Messaging, HTTP v1. Signs in with the service account file
 * from the Firebase console (FCM_SERVICE_ACCOUNT_JSON_PATH). The same
 * Firebase project reaches Android directly and iPhones through APNs.
 */
class FcmClient
{
    private const TOKEN_URL = 'https://oauth2.googleapis.com/token';

    private const SCOPE = 'https://www.googleapis.com/auth/firebase.messaging';

    private ?array $account = null;

    public function isConfigured(): bool
    {
        return $this->account() !== null;
    }

    public function projectId(): ?string
    {
        return $this->account()['project_id'] ?? null;
    }

    /**
     * @param  array<string, mixed>  $data  values the app reads when the notice is tapped
     * @return bool false when the token is dead and should be dropped
     *
     * @throws PushFailed on anything that is not the token's fault
     */
    public function send(string $token, string $title, string $body, array $data = []): bool
    {
        $message = [
            'token' => $token,
            'notification' => ['title' => $title, 'body' => $body],
            'android' => [
                'priority' => 'HIGH',
                'notification' => ['channel_id' => 'akilil_default', 'visibility' => 'PRIVATE'],
            ],
            'apns' => [
                'headers' => ['apns-priority' => '10'],
                'payload' => ['aps' => ['sound' => 'default']],
            ],
        ];
        if ($data !== []) {
            // FCM accepts text values only.
            $message['data'] = array_map(strval(...), array_filter($data, fn ($v) => $v !== null));
        }

        try {
            $response = Http::withToken($this->accessToken())
                ->acceptJson()->timeout(10)
                ->post("https://fcm.googleapis.com/v1/projects/{$this->projectId()}/messages:send", ['message' => $message]);
        } catch (ConnectionException $e) {
            throw new PushFailed('Firebase is unreachable.', previous: $e);
        }

        if ($response->successful()) {
            return true;
        }

        $code = collect($response->json('error.details', []))->pluck('errorCode')->filter()->first();
        // UNREGISTERED: the app was removed. SENDER_ID_MISMATCH: the token
        // belongs to another Firebase project. Neither will ever work again.
        if (in_array($code, ['UNREGISTERED', 'SENDER_ID_MISMATCH'], true)) {
            return false;
        }
        $badToken = collect($response->json('error.details', []))
            ->flatMap(fn ($d) => $d['fieldViolations'] ?? [])
            ->contains(fn ($v) => ($v['field'] ?? '') === 'message.token');
        if ($badToken) {
            return false;
        }
        if ($response->status() === 401) {
            Cache::forget($this->cacheKey());
        }

        throw new PushFailed("Firebase answered {$response->status()} ".($code ?: $response->json('error.status', '')));
    }

    /** @throws PushFailed when Google refuses the service account */
    public function accessToken(): string
    {
        $cached = Cache::get($this->cacheKey());
        if (is_string($cached)) {
            return $cached;
        }

        $account = $this->account() ?? throw new PushFailed('Firebase is not configured.');
        $now = time();
        try {
            $assertion = JWT::encode([
                'iss' => $account['client_email'],
                'scope' => self::SCOPE,
                'aud' => self::TOKEN_URL,
                'iat' => $now,
                'exp' => $now + 3600,
            ], $account['private_key'], 'RS256');

            $response = Http::asForm()->timeout(10)->post(self::TOKEN_URL, [
                'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer',
                'assertion' => $assertion,
            ]);
        } catch (ConnectionException $e) {
            throw new PushFailed('Google sign-in is unreachable.', previous: $e);
        } catch (\DomainException $e) {
            throw new PushFailed('The Firebase service account key is not valid.', previous: $e);
        }

        $token = $response->json('access_token');
        if (! $response->successful() || ! is_string($token)) {
            throw new PushFailed('Google refused the Firebase service account: '.$response->json('error', (string) $response->status()));
        }
        Cache::put($this->cacheKey(), $token, max(60, (int) $response->json('expires_in', 3600) - 300));

        return $token;
    }

    /** @return array{project_id:string, client_email:string, private_key:string}|null */
    private function account(): ?array
    {
        if ($this->account !== null) {
            return $this->account;
        }
        $path = (string) config('services.fcm.service_account');
        if ($path === '') {
            return null;
        }
        $path = preg_match('#^(/|[A-Za-z]:)#', $path) ? $path : base_path($path);
        if (! is_file($path) || ! is_readable($path)) {
            return null;
        }
        $json = json_decode((string) file_get_contents($path), true);
        foreach (['project_id', 'client_email', 'private_key'] as $key) {
            if (empty($json[$key])) {
                return null;
            }
        }

        return $this->account = $json;
    }

    private function cacheKey(): string
    {
        return 'fcm-token:'.sha1((string) $this->projectId());
    }
}
