# Descobre as ingestões: toda pasta ingestoes/<nome>/ com ingestao.yaml vira um
# módulo "ingestao" (pastas começando com "_", como o _template, ficam de fora).
# Ninguém edita este arquivo para adicionar uma ingestão.

locals {
  pasta_ingestoes = "${path.root}/../../ingestoes"

  manifestos = {
    for arquivo in fileset(local.pasta_ingestoes, "*/ingestao.yaml") :
    dirname(arquivo) => yamldecode(file("${local.pasta_ingestoes}/${arquivo}"))
    if !startswith(dirname(arquivo), "_")
  }
}

module "ingestao" {
  source   = "./modules/ingestao"
  for_each = local.manifestos

  nome       = each.key
  manifesto  = each.value
  pasta      = "${local.pasta_ingestoes}/${each.key}"
  project_id = var.project_id
  region     = var.region
  ambiente   = var.ambiente
}

output "ingestoes" {
  description = "Job, dataset e SA de cada ingestão."
  value       = { for nome, m in module.ingestao : nome => { job = m.job, dataset = m.dataset, service_account = m.service_account } }
}
