<?php

namespace Tests\Unit;

use App\Services\EditalScraper;
use Tests\TestCase;

class EditalScraperTest extends TestCase
{
    public function test_extrai_pci_concursos_titulo_link_cargo_salario_e_data(): void
    {
        $html = <<<'HTML'
        <div class="ca">
          <a href="https://www.pciconcursos.com.br/noticias/agsus" title="AgSUS">AgSUS - Agência Brasileira</a>
          <div class="cd">Cadastro de reserva até R$ 8.800,00<br><span>Psicólogo</span></div>
          <div class="ce"><span>16/10/2026</span></div>
        </div>
        <div class="ca">
          <a href="/noticias/sem-protocolo" title="Sem protocolo">Prefeitura X</a>
          <div class="cd">Vagas diversas</div>
          <div class="ce"><span>15/10/2026</span></div>
        </div>
        HTML;

        $candidatos = EditalScraper::extrairPciConcursos($html, 'https://www.pciconcursos.com.br/concursos/');

        $this->assertCount(2, $candidatos);
        $this->assertSame('AgSUS - Agência Brasileira', $candidatos[0]['titulo']);
        $this->assertSame('https://www.pciconcursos.com.br/noticias/agsus', $candidatos[0]['link']);
        $this->assertStringContainsString('Psicólogo', $candidatos[0]['resumo']);
        $this->assertSame('16/10/2026', $candidatos[0]['publicadoEm']);
        $this->assertSame('https://www.pciconcursos.com.br/noticias/sem-protocolo', $candidatos[1]['link']);
    }

    public function test_pci_concursos_ignora_itens_sem_link(): void
    {
        $html = '<div class="ca"><div class="cd">sem link, sem âncora</div></div>';
        $this->assertSame([], EditalScraper::extrairPciConcursos($html));
    }

    public function test_extrai_folha_dirigida_so_links_de_noticia_sem_duplicar(): void
    {
        $html = <<<'HTML'
        <article>
          <a title="x" href="/n/concurso-trt8">Concurso TRT8: salários</a>
        </article>
        <article>
          <a title="x" href="/n/concurso-trt8">Concurso TRT8: salários</a>
        </article>
        <nav><a href="/n/outra-categoria">Menu lateral</a></nav>
        HTML;

        $candidatos = EditalScraper::extrairFolhaDirigida($html);

        $this->assertCount(1, $candidatos);
        $this->assertSame('Concurso TRT8: salários', $candidatos[0]['titulo']);
        $this->assertSame('https://folha.qconcursos.com/n/concurso-trt8', $candidatos[0]['link']);
    }

    public function test_extrai_gran_cursos_mantem_so_titulos_com_concurso_e_deduplica(): void
    {
        $html = <<<'HTML'
        <article><a href="/concurso-cgu/">Concurso CGU 2026: inscrições abertas!</a></article>
        <h2><a href="/concurso-cgu/">Concurso CGU 2026: inscrições abertas!</a></h2>
        <h3><a href="/sobre-nos/">Sobre a empresa</a></h3>
        HTML;

        $candidatos = EditalScraper::extrairGranCursos($html);

        $this->assertCount(1, $candidatos);
        $this->assertSame('https://blog.grancursosonline.com.br/concurso-cgu/', $candidatos[0]['link']);
    }

    public function test_extrai_diario_oficial_titulo_link_resumo_e_data(): void
    {
        $html = <<<'HTML'
        <div class="resultado">
          <ol class="dou-hierarquia breadcrumb">
            <li class="breadcrumb-item publication-info-marker">Edição Nº 193-C de 13/10/2026 - Pág. 5</li>
          </ol>
          <h5 class="title-marker">
            <a href="/web/dou/-/portaria-738043075">Portaria SPU/MGI Nº 6.906</a>
          </h5>
          <p class="abstract-marker">Resumo da portaria publicada.</p>
        </div>
        HTML;

        $candidatos = EditalScraper::extrairDiarioOficial($html);

        $this->assertCount(1, $candidatos);
        $this->assertSame('Portaria SPU/MGI Nº 6.906', $candidatos[0]['titulo']);
        $this->assertSame('https://www.in.gov.br/web/dou/-/portaria-738043075', $candidatos[0]['link']);
        $this->assertSame('Resumo da portaria publicada.', $candidatos[0]['resumo']);
        $this->assertStringContainsString('13/10/2026', $candidatos[0]['publicadoEm']);
    }

    public function test_diario_oficial_retorna_vazio_sem_resultado(): void
    {
        $this->assertSame([], EditalScraper::extrairDiarioOficial('<div class="sem-resultados"></div>'));
    }

    public function test_extrai_cargo_salario_do_resumo_concatenado_do_pci(): void
    {
        $r = EditalScraper::extrairCargoSalario('15 vagas até R$ 35.874,14Juiz SubstitutoSuperior');
        $this->assertSame('Juiz Substituto', $r['cargo']);
        $this->assertSame('35.874,14', $r['salario']);
    }

    public function test_extrai_cargo_salario_composto(): void
    {
        $r = EditalScraper::extrairCargoSalario('61 vagas até R$ 3.242,00Vários CargosMédio / Técnico / Superior');
        $this->assertSame('Vários Cargos', $r['cargo']);
        $this->assertSame('3.242,00', $r['salario']);
    }

    public function test_extrai_cargo_salario_cadastro_de_reserva(): void
    {
        $r = EditalScraper::extrairCargoSalario('Cadastro de Reserva até R$ 14.423,49Vários CargosFundamental');
        $this->assertSame('Vários Cargos', $r['cargo']);
        $this->assertSame('14.423,49', $r['salario']);
    }

    public function test_extrai_cargo_salario_vazio_quando_nao_casa(): void
    {
        $r = EditalScraper::extrairCargoSalario('Resumo da portaria publicada.');
        $this->assertSame('', $r['cargo']);
        $this->assertSame('', $r['salario']);
    }

    public function test_termos_diario_oficial_geram_urls_validas(): void
    {
        $termos = EditalScraper::termosDiarioOficial();
        $this->assertNotEmpty($termos);
        foreach ($termos as $termo) {
            $url = EditalScraper::urlBuscaDiarioOficial($termo);
            $parsed = parse_url($url);
            $this->assertSame('www.in.gov.br', $parsed['host']);
            parse_str($parsed['query'], $query);
            $this->assertSame($termo, $query['q']);
        }
    }
}
