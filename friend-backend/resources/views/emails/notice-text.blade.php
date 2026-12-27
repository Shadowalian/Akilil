{!! $greeting !!}

@if ($title){!! $title !!}

@endif
@foreach ($introLines as $line)
{!! $line !!}

@endforeach
@if ($card){!! $card['label'] !!}: {!! $card['value'] !!}{!! $card['below'] ? ' ('.$card['below'].')' : '' !!}

@endif
@foreach ($facts as $label => $value)
{!! $label !!}: {!! $value !!}
@endforeach

@isset($actionText){!! $actionText !!}:
{!! $actionUrl !!}

@endisset
@if ($code){!! $code['label'] !!}: {!! $code['code'] !!}

@endif
@if ($note){!! $note !!}

@endif
@foreach ($outroLines as $line)
{!! $line !!}

@endforeach
@if ($aside){!! $aside['question'] !!} {!! $aside['answer'] !!}

@endif
Akilil
