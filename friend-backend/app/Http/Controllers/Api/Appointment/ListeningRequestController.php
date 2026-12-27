<?php

namespace App\Http\Controllers\Api\Appointment;

use App\Http\Controllers\Controller;
use App\Http\Resources\AppointmentResource;
use App\Models\Appointment;
use App\Models\ProfessionalProfile;
use App\Models\User;
use App\Notifications\BookingRequestedNotification;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;

/**
 * Client asks a professional for an on-demand listening session.
 * Allowed when the pro offers free listening (or rate is $0).
 * Stays pending until the pro accepts or declines (AppointmentController).
 */
class ListeningRequestController extends Controller
{
    /**
     * POST /api/appointments/listening-request
     */
    public function store(Request $request): JsonResponse
    {
        $client = $request->user();
        abort_unless($client->role === 'user', 403, 'Only clients can request listening.');

        $data = $request->validate([
            'professional_user_id' => ['required', 'integer', 'exists:users,id'],
            'message' => ['nullable', 'string', 'max:1000'],
            'session_type' => ['nullable', 'in:video,voice'],
        ]);

        $pro = User::where('id', $data['professional_user_id'])
            ->where('role', 'professional')
            ->firstOrFail();

        $profile = ProfessionalProfile::where('user_id', $pro->id)->first();
        abort_unless($profile, 422, 'Professional has no profile.');
        abort_unless($profile->verification_status === 'approved', 422, 'Professional is not verified.');
        abort_unless($profile->is_accepting_clients, 422, 'Professional is not accepting clients.');

        $offersFree = (bool) ($profile->offers_free_listening ?? false)
            || (int) $profile->hourly_rate_cents === 0;
        abort_unless($offersFree, 422, 'This listener is not offering free listening right now.');

        // One open request per client↔pro pair.
        $existing = Appointment::where('user_id', $client->id)
            ->where('professional_user_id', $pro->id)
            ->where('kind', 'listening_request')
            ->whereIn('status', ['pending', 'confirmed', 'in_progress'])
            // One nobody answered within the hour no longer counts.
            ->where('scheduled_at', '>', now()->subHour())
            ->exists();
        if ($existing) {
            throw ValidationException::withMessages([
                'professional_user_id' => ['You already have an open listening request with this listener.'],
            ]);
        }

        $duration = (int) ($profile->session_duration_minutes ?: 45);

        $appt = Appointment::create([
            'user_id' => $client->id,
            'professional_user_id' => $pro->id,
            'professional_profile_id' => $profile->id,
            'scheduled_at' => now()->subMinute(),
            'duration_minutes' => $duration,
            'session_type' => $data['session_type'] ?? 'video',
            'kind' => 'listening_request',
            'status' => 'pending',
            'price_cents' => 0,
            'currency' => $profile->currency ?? 'USD',
            'user_timezone' => $client->timezone ?? 'UTC',
            'professional_timezone' => $pro->timezone ?? 'UTC',
            'client_note' => $data['message'] ?? null,
        ]);

        $appt->load(['client', 'professional']);
        $pro->notify(new BookingRequestedNotification($appt));

        return response()->json([
            'message' => 'Listening request sent. Waiting for the listener to accept.',
            'appointment' => (new AppointmentResource($appt))->toArray($request),
        ], 201);
    }
}
