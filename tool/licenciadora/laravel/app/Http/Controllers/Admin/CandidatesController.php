<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Services\CandidateReview;
use Illuminate\Http\Request;
use InvalidArgumentException;
use JsonException;

class CandidatesController extends Controller
{
    public function __construct(private readonly CandidateReview $review) {}

    public function index() { return response()->json($this->review->pending()); }

    public function review(Request $request, int $id, string $action)
    {
        try {
            $data=json_decode($request->getContent() ?: '{}',true,32,JSON_THROW_ON_ERROR);
            if (! is_array($data)) throw new InvalidArgumentException('Dados inválidos.');
            [$status,$response]=$this->review->review($id,$action,$data);
            return response()->json($response,$status);
        } catch (JsonException|InvalidArgumentException $error) {
            return response()->json(['erro'=>$error->getMessage()],400);
        }
    }
}
