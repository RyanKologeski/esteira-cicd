# Descobre as ingestões: toda pasta ingestion/batch/<marca>/<fonte>/
# com um ingestao.yaml vira um módulo "ingestao", identificado por
# "<marca>/<fonte>". Pastas que começam com "_" (como o _template) ficam de fora.
# Só entram as ingestões com este ambiente em "ambientes:" no manifesto
#: [hml] fica só em hml; [hml, prd] vai também a prd.
# Ninguém edita este arquivo para adicionar uma fonte; só para cadastrar uma
# marca nova (em marcas_ingestao e no depends_on).

locals {
  pasta_ingestoes = "${path.root}/../../../../ingestion/batch"

  # A chave é "<marca>/<fonte>", sempre com "/". Não usar dirname/basename aqui:
  # no Windows eles devolvem "\" e a chave mudaria conforme a máquina.
  todos_manifestos = {
    for arquivo in fileset(local.pasta_ingestoes, "*/*/ingestao.yaml") :
    trimsuffix(arquivo, "/ingestao.yaml") => yamldecode(file("${local.pasta_ingestoes}/${arquivo}"))
    if !anytrue([for parte in split("/", arquivo) : startswith(parte, "_")])
  }

  # Sem "ambientes:" a ingestão não entra em ambiente nenhum (o teste do
  # contrato exige o campo).
  manifestos = {
    for chave, m in local.todos_manifestos : chave => m
    if contains(try(tolist(m.ambientes), []), local.ambiente)
  }

  # Marcas que podem ter ingestões neste ambiente (um módulo "marca" cada).
  marcas_ingestao = {
    lab = module.marca_lab
  }
}

module "ingestao" {
  source   = "../../modules/ingestao"
  for_each = local.manifestos

  fonte     = split("/", each.key)[1]
  manifesto = each.value
  pasta     = "${local.pasta_ingestoes}/${each.key}"
  marca     = try(local.marcas_ingestao[each.value.marca], null)

  projeto              = local.projeto
  ambiente             = local.ambiente
  regiao               = local.regiao
  localizacao_bigquery = local.localizacao_bigquery
  rede                 = local.rede_vpc

  # O Job roda como a SA da marca: quem aplica precisa do serviceAccountUser
  # nela (módulo marca) antes de criar o Job.
  depends_on = [module.marca_lab]
}
