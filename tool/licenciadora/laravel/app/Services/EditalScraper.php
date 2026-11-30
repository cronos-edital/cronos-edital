<?php

namespace App\Services;

/**
 * Varre fontes públicas (PCI Concursos, Folha Dirigida, Gran Cursos e o
 * Diário Oficial da União) via HTTP simples + parse de HTML — sem
 * navegador headless, sem JavaScript. Porta do buscador do painel Dart antigo
 * (issue de migração de infraestrutura para PHP); mesmo comportamento,
 * mas candidatos entram sempre como "pendente" em editais_candidatos —
 * a aprovação automática do buscador Dart foi retirada: toda promoção a
 * edital passa por CandidateReview (revisão humana).
 */
class EditalScraper
{
    public const USER_AGENT = 'Mozilla/5.0 (compatible; CronosEditaisBot/1.0; '
        .'+https://cronos-edital.vercel.app)';

    /** @return array<int,array{titulo:string,link:string,resumo:string,publicadoEm:string}> */
    private static function doc(string $html): \DOMDocument
    {
        $doc = new \DOMDocument();
        libxml_use_internal_errors(true);
        $doc->loadHTML('<?xml encoding="utf-8"?>'.$html);
        libxml_clear_errors();
        return $doc;
    }

    private static function textoLimpo(?\DOMNode $node): string
    {
        if ($node === null) {
            return '';
        }
        return trim(preg_replace('/\s+/u', ' ', $node->textContent) ?? '');
    }

    private static function resolverLink(string $base, string $href): string
    {
        if (str_starts_with($href, 'http')) {
            return $href;
        }
        if ($base === '') {
            return $href;
        }
        $baseParts = parse_url($base);
        $origin = ($baseParts['scheme'] ?? 'https').'://'.($baseParts['host'] ?? '');
        if (str_starts_with($href, '/')) {
            return $origin.$href;
        }
        $basePath = rtrim($baseParts['path'] ?? '/', '/');
        return $origin.$basePath.'/'.$href;
    }

    /** @return array<int,array{titulo:string,link:string,resumo:string,publicadoEm:string}> */
    public static function extrairPciConcursos(string $html, string $base = ''): array
    {
        $doc = self::doc($html);
        $xpath = new \DOMXPath($doc);
        $itens = $xpath->query("//*[contains(concat(' ', normalize-space(@class), ' '), ' ca ')]");
        $candidatos = [];
        foreach ($itens as $item) {
            $links = $xpath->query('.//a', $item);
            $link = $links->length > 0 ? $links->item(0) : null;
            if ($link === null) {
                continue;
            }
            $href = $link->attributes?->getNamedItem('href')?->nodeValue;
            if ($href === null || $href === '') {
                continue;
            }
            $cd = $xpath->query(".//*[contains(concat(' ', normalize-space(@class), ' '), ' cd ')]", $item);
            $ceSpan = $xpath->query(
                ".//*[contains(concat(' ', normalize-space(@class), ' '), ' ce ')]//span",
                $item,
            );
            $candidatos[] = [
                'titulo' => self::textoLimpo($link),
                'link' => self::resolverLink($base, $href),
                'resumo' => self::textoLimpo($cd->length > 0 ? $cd->item(0) : null),
                'publicadoEm' => self::textoLimpo($ceSpan->length > 0 ? $ceSpan->item(0) : null),
            ];
        }
        return $candidatos;
    }

    /** @return array<int,array{titulo:string,link:string,resumo:string,publicadoEm:string}> */
    public static function extrairFolhaDirigida(string $html, string $base = 'https://folha.qconcursos.com'): array
    {
        $doc = self::doc($html);
        $xpath = new \DOMXPath($doc);
        $links = $xpath->query('//article//a');
        $vistos = [];
        $candidatos = [];
        foreach ($links as $link) {
            $href = $link->attributes?->getNamedItem('href')?->nodeValue;
            if ($href === null || !str_starts_with($href, '/n/')) {
                continue;
            }
            $titulo = self::textoLimpo($link);
            if ($titulo === '') {
                continue;
            }
            $urlCompleta = self::resolverLink($base, $href);
            if (isset($vistos[$urlCompleta])) {
                continue;
            }
            $vistos[$urlCompleta] = true;
            $candidatos[] = ['titulo' => $titulo, 'link' => $urlCompleta, 'resumo' => '', 'publicadoEm' => ''];
        }
        return $candidatos;
    }

    /** @return array<int,array{titulo:string,link:string,resumo:string,publicadoEm:string}> */
    public static function extrairGranCursos(string $html, string $base = 'https://blog.grancursosonline.com.br/'): array
    {
        $doc = self::doc($html);
        $xpath = new \DOMXPath($doc);
        $links = $xpath->query('//article//a | //h2//a | //h3//a');
        $vistos = [];
        $candidatos = [];
        foreach ($links as $link) {
            $href = $link->attributes?->getNamedItem('href')?->nodeValue;
            $titulo = self::textoLimpo($link);
            if ($href === null || $titulo === '') {
                continue;
            }
            if (!str_contains(mb_strtolower($titulo), 'concurso')) {
                continue;
            }
            $urlCompleta = self::resolverLink($base, $href);
            if (isset($vistos[$urlCompleta])) {
                continue;
            }
            $vistos[$urlCompleta] = true;
            $candidatos[] = ['titulo' => $titulo, 'link' => $urlCompleta, 'resumo' => '', 'publicadoEm' => ''];
        }
        return $candidatos;
    }

    /** @return array<int,array{titulo:string,link:string,resumo:string,publicadoEm:string}> */
    public static function extrairDiarioOficial(string $html, string $base = 'https://www.in.gov.br'): array
    {
        $doc = self::doc($html);
        $xpath = new \DOMXPath($doc);
        $resultados = $xpath->query("//*[contains(concat(' ', normalize-space(@class), ' '), ' resultado ')]");
        if ($resultados->length === 0) {
            return [];
        }
        $resultado = $resultados->item(0);
        $links = $xpath->query(
            ".//*[contains(concat(' ', normalize-space(@class), ' '), ' title-marker ')]//a",
            $resultado,
        );
        if ($links->length === 0) {
            return [];
        }
        $link = $links->item(0);
        $href = $link->attributes?->getNamedItem('href')?->nodeValue;
        if ($href === null) {
            return [];
        }
        $abstract = $xpath->query(
            ".//*[contains(concat(' ', normalize-space(@class), ' '), ' abstract-marker ')]",
            $resultado,
        );
        $publicationInfo = $xpath->query(
            ".//*[contains(concat(' ', normalize-space(@class), ' '), ' publication-info-marker ')]",
            $resultado,
        );
        return [[
            'titulo' => self::textoLimpo($link),
            'link' => self::resolverLink($base, $href),
            'resumo' => self::textoLimpo($abstract->length > 0 ? $abstract->item(0) : null),
            'publicadoEm' => self::textoLimpo($publicationInfo->length > 0 ? $publicationInfo->item(0) : null),
        ]];
    }

    /** @return array{cargo:string,salario:string} */
    public static function extrairCargoSalario(string $resumo): array
    {
        $pattern = '/R\$\s*([\d.,]+)(.*?)'
            .'((?:Fundamental|Médio|Técnico|Superior)'
            .'(?:\s*\/\s*(?:Fundamental|Médio|Técnico|Superior))*)\s*$/u';
        if (!preg_match($pattern, $resumo, $matches)) {
            return ['cargo' => '', 'salario' => ''];
        }
        return ['cargo' => trim($matches[2]), 'salario' => trim($matches[1])];
    }

    /** @return array<int,string> */
    public static function termosDiarioOficial(): array
    {
        return [
            'edital de abertura concurso público',
            'concurso público retificação edital',
            'concurso público edital de abertura vagas',
            'edital concurso público nível superior',
        ];
    }

    public static function urlBuscaDiarioOficial(string $termo): string
    {
        return 'https://www.in.gov.br/consulta/-/buscar/dou'
            .'?q='.rawurlencode($termo)
            .'&s=todos&exactDate=personalizado&sortType=0';
    }
}
