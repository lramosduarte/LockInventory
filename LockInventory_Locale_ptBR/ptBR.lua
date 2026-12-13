-- Brazilian Portuguese (ptBR) Language Pack for Lock Inventory
-- Uses the public LockInventoryAPI.RegisterLocale extension hook.

if not LockInventoryAPI or not LockInventoryAPI.RegisterLocale then
    return
end

LockInventoryAPI.RegisterLocale("ptBR", "Portugues (Brasil)", {
    ADDON_LOADED = "Carregado v%s. Digite /li ou /lockinv para abrir a configuracao.",

    -- Categories
    CAT_AUTO = "Auto (Tipo do Item)",
    CAT_EQUIPMENT = "Equipamento",
    CAT_CONSUMABLE = "Consumiveis",
    CAT_REAGENT = "Reagentes",
    CAT_RECIPE = "Receitas",
    CAT_QUEST = "Missao",
    CAT_CONTAINER = "Conteineres",
    CAT_ESSENTIALS = "Essenciais",
    CAT_MISC = "Diversos",

    -- Lock & Protection Messages
    ITEM_LOCKED = "Bloqueado %s |cff9e9e9e(Categoria: %s)|r",
    ITEM_UNLOCKED = "Desbloqueado %s",
    ITEM_LOCKED_BY_SET_NOTICE = "%s tambem esta protegido por Set de Equipamento (%s).",
    ITEM_IN_SET_CANNOT_AUTOSELL = "Nao e possivel colocar %s no Auto-Sell: item pertence ao Set (%s).",
    ITEM_LOCKED_REMOVED_FOR_AUTOSELL = "%s removido dos Protegidos e adicionado ao Auto-Sell.",
    ITEM_AUTOSELL_REMOVED_FOR_LOCK = "%s removido do Auto-Sell e adicionado aos Protegidos.",
    ITEM_AUTOSELL_ADDED = "%s adicionado a lista de Auto-Sell.",
    ITEM_AUTOSELL_REMOVED = "%s removido da lista de Auto-Sell.",
    SETS_REFRESHED = "Sets de equipamento atualizados (%d itens).",

    -- Guard Warnings
    BLOCKED_SELL = "Venda bloqueada de %s (%s).",
    BLOCKED_DELETE = "Exclusao bloqueada de %s (%s).",
    BLOCKED_DISENCHANT = "%s bloqueado em %s (%s).",
    AUTO_BUYBACK_TRIGGERED = "Recompra de emergencia restaurou o item protegido %s (%s)!",

    -- Reasons
    REASON_MANUAL_LOCK = "Bloqueado: %s",
    REASON_DEFAULT_LIST = "Lista Padrao de Protecao",
    REASON_EQUIPMENT_SET = "Set de Equipamento: %s",
    REASON_QUEST_ITEM = "Item de Missao",

    -- Tooltip
    TOOLTIP_PROTECTED = "Protegido",
    TOOLTIP_AUTOSELL = "Auto-Sell: Marcado para venda no NPC",
    TOOLTIP_HINT_LOCK = "Alt+Clique Esquerdo para bloquear/desbloquear",

    -- Auto-Sell
    SELL_BTN_LABEL = "Vender (%d)",
    SELL_BTN_EMPTY = "Vender (0)",
    SELL_BTN_TAG_LIST = "|cffff8a65[Lista]|r ",
    SELL_BTN_TAG_JUNK = "|cff9e9e9e[Junk]|r ",
    SELL_BTN_TOOLTIP_TITLE = "Lock Inventory — Vender Itens",
    SELL_BTN_TOOLTIP_EMPTY = "Nenhum item vendavel (cinza ou lista Auto-Sell) encontrado nas bolsas.",
    SELL_BTN_TOOLTIP_SUMMARY = "%d slot(s) na fila de venda",
    SELL_PREVIEW_TOTAL = "Previsao Total da Venda:",
    SELL_PREVIEW_GREY = "Cinzas / Junk (%d):",
    SELL_PREVIEW_LIST = "Lista Auto-Sell (%d):",
    SELL_BTN_TOOLTIP_BREAKDOWN = "Cinzas/Junk: %d  |  Lista Auto-Sell: %d",
    SELL_BTN_TOOLTIP_MORE = "... e mais %d item(ns)",
    SELL_BTN_TOOLTIP_AUTO_ON = "Venda automatica ao abrir NPC: |cff4caf50ATIVADA|r",
    SELL_BTN_TOOLTIP_AUTO_OFF = "Venda automatica ao abrir NPC: |cffff9800MANUAL (so botao)|r",
    SELL_BTN_TOOLTIP_HINT = "Clique Esquerdo: Vender fila  |  Clique Direito: Abrir Lock Inventory",
    SELL_DONE = "Vendido(s) %d pilha(s) de itens por %s.",
    SELL_NONE = "Nenhum item para vender.",
    SELL_IN_PROGRESS = "Venda ja esta em andamento...",
    SELL_CANCELLED_COMBAT = "Venda interrompida por entrar em combate.",

    -- Temporary Vendor Lock Bypass
    VENDOR_BYPASS_ENABLED = "Bloqueio no NPC |cffff9800pausado temporariamente|r nesta visita (reativa ao fechar o NPC).",
    VENDOR_BYPASS_DISABLED = "Protecao de bloqueio no NPC |cff4caf50reativada|r.",
    BYPASS_TOOLTIP_TITLE = "Lock Inventory — Bloqueio no NPC",
    BYPASS_TOOLTIP_ACTIVE = "Status: |cff4caf50ATIVO|r (itens protegidos bloqueados para venda)",
    BYPASS_TOOLTIP_PAUSED = "Status: |cffff5252PAUSADO TEMPORARIAMENTE|r (somente nesta visita)",
    BYPASS_TOOLTIP_HINT_PAUSE = "Clique para remover temporariamente o bloqueio e mover ou vender itens livremente. Reativa automaticamente ao fechar o NPC.",
    BYPASS_TOOLTIP_HINT_RESUME = "Clique para reativar a protecao de venda imediatamente.",

    -- UI Tabs & Controls
    TAB_PROTECTED = "Protegidos",
    TAB_AUTOSELL = "Auto-Sell",
    TAB_SETTINGS = "Configuracoes",

    UI_DROP_PROTECTED = "Arraste um item aqui ou digite ItemID/Link para Proteger",
    UI_DROP_AUTOSELL = "Arraste um item aqui ou digite ItemID/Link para Auto-Sell",
    UI_ADD = "Adicionar",
    UI_REMOVE = "Remover",
    UI_NEW_CATEGORY = "Nova Categoria",
    UI_CREATE = "Criar",
    UI_DELETE_CATEGORY = "Excluir Cat.",
    UI_ALL_CATEGORIES = "Todas as Categorias",
    UI_TARGET_CATEGORY = "Categoria do Lock (Mouse):",
    UI_FILTER_CATEGORY = "Categoria:",
    UI_EQUIP_SETS_HEADER = "Sets de Equipamento Protegidos (%d itens)",
    UI_PROTECTED_ITEMS_HEADER = "Itens Protegidos (%d)",
    UI_AUTOSELL_ITEMS_HEADER = "Lista de Auto-Sell (%d itens)",
    UI_RESTORE_DEFAULTS = "Restaurar Padrao",
    UI_DEFAULTS_RESTORED = "Lista padrao de itens essenciais restaurada.",
    UI_CAT_CREATED = "Categoria '%s' criada.",
    UI_CAT_EXISTS = "Categoria '%s' ja existe.",
    UI_CAT_DELETED = "Categoria '%s' excluida (itens movidos para Diversos).",
    UI_CAT_EMPTY_NAME = "Digite um nome para a categoria.",
    UI_INVALID_ITEM = "Item invalido. Arraste um item ou cole um ItemID/Link valido.",
    UI_CATEGORY_ENABLED = "Protecao da categoria ativa",
    UI_OPEN_BAGS_TIP = "Dica: Use %s em qualquer item da bolsa para Lock/Unlock, ou %s para Auto-Sell.",
    UI_BLIZZ_DESC = "Protege itens contra venda, exclusao e desencantamento com lock pelo mouse, categorias, sets de equipamento e Auto-Sell configuravel.",
    UI_OPEN_PROTECTED_BTN = "Itens Protegidos",
    UI_OPEN_AUTOSELL_BTN = "Lista Auto-Sell",

    -- Settings
    SET_AUTOSELL_ON_OPEN = "Vender automaticamente ao abrir o NPC",
    SET_SELL_GREY = "Incluir itens Cinzas (Junk) na venda",
    SET_PROTECT_SETS = "Proteger itens em Sets de Equipamento (Blizzard + ItemRack)",
    SET_PROTECT_DEFAULT = "Proteger lista padrao de essenciais (Hearthstone, ferramentas, etc.)",
    SET_PROTECT_QUEST = "Proteger itens de Missao automaticamente",
    SET_BLOCK_SELL = "Bloquear venda de itens protegidos no NPC (overlay no slot)",
    SET_AUTO_BUYBACK = "Recompra de emergencia (Auto-Buyback) se item protegido for vendido",
    SET_BLOCK_DELETE = "Bloquear exclusao/destruicao de itens protegidos",
    SET_BLOCK_DISENCHANT = "Bloquear Desencantar / Moagem / Prospeccao em itens protegidos",
    SET_SHOW_BAG_ICONS = "Mostrar icones de cadeado / set / moeda nas bolsas",
    SET_SHOW_TOOLTIP = "Mostrar status de protecao e Auto-Sell no Tooltip",
    SET_DEBUG = "Ativar logs de debug no chat",
    SET_LOCK_KEYBIND = "Atalho do mouse para Lock / Unlock:",
    SET_AUTOSELL_KEYBIND = "Atalho do mouse para lista Auto-Sell:",
    SET_LANGUAGE = "Idioma (instale pacotes Locale para mais):",
    LANG_AUTO = "Automatico (Cliente)",

    KEY_ALT_LEFT = "Alt + Clique Esquerdo",
    KEY_ALT_RIGHT = "Alt + Clique Direito",
    KEY_CTRL_ALT_LEFT = "Ctrl + Alt + Clique Esquerdo",
    KEY_SHIFT_ALT_LEFT = "Shift + Alt + Clique Esquerdo",
    KEY_SHIFT_ALT_RIGHT = "Shift + Alt + Clique Direito",
    KEY_DISABLED = "Desativado",

    -- Slash help
    SLASH_HELP = "Comandos: /li (abrir janela) | /li sell (vender agora) | /li sets (atualizar sets) | /li lock <link/ID> | /li unlock <link/ID> | /li autosell <link/ID> | /li cat add <nome>",
})
