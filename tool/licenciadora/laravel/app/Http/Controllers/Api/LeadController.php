<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use JsonException;

class LeadController extends Controller
{
    public function store(Request $request)
    {
        try {
            $data = json_decode($request->getContent(), true, 32, JSON_THROW_ON_ERROR);
        } catch (JsonException) {
            return response()->json(['erro'=>'JSON inválido.'], 400);
        }
        if (! is_array($data) || array_is_list($data)) return response()->json(['erro'=>'Dados inválidos.'], 400);
        foreach (['nome','email','whatsapp','origem'] as $field) {
            if (isset($data[$field]) && ! is_string($data[$field])) {
                return response()->json(['erro'=>'Dados inválidos.'], 400);
            }
        }
        $name = trim($data['nome'] ?? '');
        $email = trim($data['email'] ?? '');
        $digits = preg_replace('/\D/', '', $data['whatsapp'] ?? '');
        if ($name === '' || mb_strlen($name) > 120) return response()->json(['erro'=>'Informe o nome.'], 400);
        if (! filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email) > 160) {
            return response()->json(['erro'=>'Informe um e-mail válido.'], 400);
        }
        if (strlen($digits) < 10 || strlen($digits) > 13) {
            return response()->json(['erro'=>'Informe um WhatsApp válido.'], 400);
        }
        DB::table('leads_marketing')->insert(['nome'=>$name, 'email'=>$email, 'whatsapp'=>$digits,
            'origem'=>mb_substr(trim($data['origem'] ?? ''), 0, 80)]);
        return response()->json(['ok'=>true], 201);
    }
}
