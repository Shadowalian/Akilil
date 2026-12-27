@extends('payments.layout')
@section('title', 'Test payment')
@section('content')
    <div class="notice">Test mode. No real money moves.</div>
    <h1>Akilil wallet top-up</h1>
    <p class="amount">{{ number_format($payment['amount_cents'] / 100, 2) }} {{ $payment['currency'] }}</p>
    <form method="post" action="{{ route('payments.simulate.submit', ['reference' => $reference]) }}">
        <button name="outcome" value="pay">Pay {{ number_format($payment['amount_cents'] / 100, 2) }} {{ $payment['currency'] }}</button>
    </form>
@endsection
