<?php

namespace App\Console\Commands;

use App\Services\EditalScraper;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Throwable;

/**
 * Porta de tool/licenciadora/bin/buscar_editais.dart (Dart) para PHP.
 *
 * Varre as mesmas 4 fontes públicas e grava cada achado em
 * editais_candidatos sempre com status "pendente" — a aprovação
 * automática que existia no buscador Dart foi removida; toda promoção a
 * edital passa pela revisão humana já implementada em CandidateReview.
 *
 * Pensado para rodar via cron da HostGator (cPanel Cron Jobs), não mais
 * via processo Dart de longa duração.
 */
class BuscarEditais extends Command
{
    protected $signature = 'editais:buscar';

    protected $description = 'Varre fontes públicas de concursos e grava candidatos pendentes de revisão.';

    public function handle(): int
    {
        $fontes = [
            'pci_concursos' => function (): array {
                $base = 'https://www.pciconcursos.com.br/concursos/';
                return EditalScraper::extrairPciConcursos($this->buscarHtml($base), $base);
            },
            'folha_dirigida' => function (): array {
                $base = 'https://folha.qconcursos.com/e/concursos-abertos';
                return EditalScraper::extrairFolhaDirigida($this->buscarHtml($base));
            },
            'gran_cursos' => function (): array {
                $base = 'https://blog.grancursosonline.com.br/';
                return EditalScraper::extrairGranCursos($this->buscarHtml($base));
            },
            'diario_oficial' => function (): array {
                $termos = EditalScraper::termosDiarioOficial();
                $termo = $termos[now()->hour % count($termos)];
                $url = EditalScraper::urlBuscaDiarioOficial($termo);
                return EditalScraper::extrairDiarioOficial($this->buscarHtml($url));
            },
        ];

        $totalEncontrados = 0;
        $totalNovos = 0;

        foreach ($fontes as $fonte => $buscar) {
            try {
                $candidatos = $buscar();
                $totalEncontrados += count($candidatos);
                $novosDaFonte = 0;
                foreach ($candidatos as $candidato) {
                    $extraido = EditalScraper::extrairCargoSalario($candidato['resumo']);
                    $inserido = DB::table('editais_candidatos')->insertOrIgnore([
                        'titulo' => $candidato['titulo'],
                        'resumo' => $candidato['resumo'],
                        'link_fonte' => $candidato['link'],
                        'fonte' => $fonte,
                        'publicado_em' => $candidato['publicadoEm'],
                        'status' => 'pendente',
                        'cargo' => $extraido['cargo'],
                        'salario' => $extraido['salario'],
                        'criado_em' => now('UTC'),
                    ]);
                    $novosDaFonte += $inserido;
                }
                $totalNovos += $novosDaFonte;
                $this->info("$fonte: ".count($candidatos)." achados, $novosDaFonte novos");
            } catch (Throwable $error) {
                $this->error("$fonte: falhou ({$error->getMessage()})");
            }
        }

        $this->info("Total: $totalEncontrados candidatos vistos, $totalNovos novos na fila.");
        return self::SUCCESS;
    }

    private function buscarHtml(string $url): string
    {
        for ($tentativa = 1; $tentativa <= 2; $tentativa++) {
            try {
                $resposta = Http::withHeaders(['User-Agent' => EditalScraper::USER_AGENT])
                    ->timeout(15)->get($url);
                if (!$resposta->successful()) {
                    throw new \RuntimeException("status {$resposta->status()} em $url");
                }
                return $resposta->body();
            } catch (Throwable $error) {
                if ($tentativa === 2) {
                    throw $error;
                }
            }
        }
        throw new \LogicException('inalcançável');
    }
}
