"""Gera pacotes .apkg reais (Anki oficial, `pip install anki`) para os testes.

Uso: python tool/anki/gerar_fixtures_apkg.py test/fixtures/anki
Saídas: novo.apkg (formato 2.1.50+, collection.anki21b + zstd),
        legado.apkg (collection.anki21, "Support older Anki versions"),
        antigo.apkg (collection.anki2, schema 11).
O conteúdo é sintético e original.
"""
import base64, os, sys, tempfile, time

from anki.collection import Collection, ExportAnkiPackageOptions
from anki.decks import DeckId

out = os.path.abspath(sys.argv[1])
os.makedirs(out, exist_ok=True)

# PNG 2x2 e um WAV curtinho, gerados aqui
PNG = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFklEQVR4nGP8z8DAwMDAxMDAwMDAAAANBAECvs9kSQAAAABJRU5ErkJggg=="
)
WAV = (b"RIFF" + (36 + 8).to_bytes(4, "little") + b"WAVEfmt " + (16).to_bytes(4, "little")
       + (1).to_bytes(2, "little") + (1).to_bytes(2, "little") + (8000).to_bytes(4, "little")
       + (8000).to_bytes(4, "little") + (1).to_bytes(2, "little") + (8).to_bytes(2, "little")
       + b"data" + (8).to_bytes(4, "little") + bytes([128, 160, 192, 160, 128, 96, 64, 96]))

tmp = tempfile.mkdtemp()
col = Collection(os.path.join(tmp, "collection.anki2"))
col.media.write_data("mapa.png", PNG)
col.media.write_data("pronuncia.wav", WAV)

def deck(name):
    return DeckId(col.decks.id(name))

d_const = deck("Direito::Constitucional")
d_port = deck("Português")
basic = col.models.by_name("Basic")
reversed_ = col.models.by_name("Basic (and reversed card)")
cloze = col.models.by_name("Cloze")

def add(model, d, fields, tags=()):
    n = col.new_note(model)
    for k, v in fields.items():
        n[k] = v
    n.tags = list(tags)
    col.add_note(n, d)
    return n

n1 = add(basic, d_const, {"Front": "Art. 5º garante <b>igualdade</b>?", "Back": "Sim, perante a lei."}, ["direito", "cf88"])
n2 = add(reversed_, d_port, {"Front": "efêmero", "Back": "passageiro"}, ["vocabulario"])
n3 = add(cloze, d_port, {"Text": "A {{c1::crase::fusão}} ocorre antes de palavra {{c2::feminina}}.", "Back Extra": "Regra geral."}, ["crase"])
n4 = add(basic, d_const, {"Front": 'Veja o mapa: <img src="mapa.png">', "Back": "Ouça [sound:pronuncia.wav]"}, ["midia"])
n5 = add(basic, d_port, {"Front": "Card suspenso", "Back": "não estudar"})

# Revisões reais pelo agendador (gera revlog e intervalos)
col.decks.select(d_const)
for _ in range(3):
    card = col.sched.getCard()
    if card is None:
        break
    col.sched.answerCard(card, 3)
c5 = n5.cards()[0]
col.sched.suspend_cards([c5.id])
col.close(downgrade=False)
col = Collection(os.path.join(tmp, "collection.anki2"))

def export(name, legacy):
    path = os.path.join(out, name)
    col.export_anki_package(
        out_path=path,
        options=ExportAnkiPackageOptions(with_scheduling=True, with_deck_configs=False, with_media=True, legacy=legacy),
        limit=None,
    )
    print(name, os.path.getsize(path))

export("novo.apkg", legacy=False)
export("legado.apkg", legacy=True)
col.close()
