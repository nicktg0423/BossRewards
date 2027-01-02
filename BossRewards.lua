local THIS_MOD = SMODS.current_mod
local cfg      = THIS_MOD.config

if cfg.enabled   == nil then cfg.enabled   = true  end

local CONFIG_VERSION = 1
if cfg.cfg_version ~= CONFIG_VERSION then cfg.cfg_version = CONFIG_VERSION end

local COBALT = HEX('0047AB')
local LIGHT  = HEX('4A9EFF')

local BR = {
    order = {},
    label = {},
    num = {},

    saved = true,
    shop_ready = false,
    shop_loading = false,
    open = nil,
    deferred_shop = false,
    picker = nil,
    picked = nil,
    use_card_wrapped = false,
}

local function log(msg)
    sendInfoMessage(msg, 'BossRewards')
end

local function run_state()
    G.GAME.ntgbr = G.GAME.ntgbr or {}
    G.GAME.ntgbr.queue = G.GAME.ntgbr.queue or {}
    return G.GAME.ntgbr
end

SMODS.Atlas {
    key = 'rewards',
    path = 'rewards.png',
    px = 71,
    py = 95,
}

SMODS.ConsumableType {
    key = 'BossReward',
    primary_colour = LIGHT,
    secondary_colour = COBALT,
    collection_rows = { 5, 5, 5 },
    loc_txt = {
        name = 'Boss Reward',
        collection = 'Boss Rewards',
        undiscovered = {
            name = 'Not Discovered',
            text = { 'Beat a Boss Blind', 'to see this reward' },
        },
    },
}

local function reward(def)
    local key = 'c_ntgbr_' .. def.key
    SMODS.Consumable {
        key = def.key,
        set = 'BossReward',
        atlas = 'rewards',
        pos = def.pos,
        name = 'Boss Reward #' .. def.num .. ': ' .. def.label,
        loc_txt = { name = def.label, text = def.text },
        config = {},
        cost = 0,
        unlocked = true,
        discovered = true,
        in_pool = function(self, args) return false end,
        can_use = def.can_use or function(self, card) return true end,
        loc_vars = def.loc_vars,
        use = function(self, card, area, copier)
            BR.take(self.key)
            def.use(self, card, area, copier)
        end,
    }
    BR.order[#BR.order + 1] = key
    BR.label[key] = '#' .. def.num .. ' ' .. def.label
    BR.num[key] = def.num
end

local function juice(card, sound)
    G.E_MANAGER:add_event(Event({ trigger = 'after', delay = 0.4, func = function()
        play_sound(sound or 'tarot1')
        card:juice_up(0.3, 0.5)
        return true
    end }))
end

reward {
    key = 'eternal_slot', num = 2, pos = { x = 1, y = 0 },
    label = '+1 Joker Slot',
    text = {
        '{C:dark_edition}+1{} Joker slot,',
        'a random Joker turns {C:attention}Eternal{}',
        '{C:inactive}(Only Jokers that can be Eternal.{}',
        '{C:inactive}If none can, just the slot){}',
    },
    use = function(self, card)
        local eligible = {}
        for _, j in ipairs(G.jokers.cards) do
            if j.config.center.eternal_compat and not j.ability.eternal and not j.ability.perishable then
                eligible[#eligible + 1] = j
            end
        end
        local target = eligible[1] and pseudorandom_element(eligible, pseudoseed('ntgbr_eternal')) or nil

        G.E_MANAGER:add_event(Event({ func = function()
            if G.jokers then G.jokers.config.card_limit = G.jokers.config.card_limit + 1 end
            return true
        end }))
        G.E_MANAGER:add_event(Event({ trigger = 'after', delay = 0.4, func = function()
            play_sound('tarot1')
            card:juice_up(0.3, 0.5)
            if target and target.area == G.jokers then
                target:set_eternal(true)
                target:juice_up(0.5, 0.5)
                card_eval_status_text(target, 'extra', nil, nil, nil, { message = 'Eternal!', colour = HEX('c75985') })
            end
            return true
        end }))
        delay(0.6)
    end,
}

reward {
    key = 'rewind', num = 3, pos = { x = 2, y = 0 },
    label = 'Go Back 1 Ante',
    text = {
        'Go back {C:attention}1{} Ante,',
        'and gain {C:attention}+1{} hand size',
    },
    use = function(self, card)
        juice(card)
        ease_ante(-1)
        G.GAME.round_resets.blind_ante = G.GAME.round_resets.blind_ante or G.GAME.round_resets.ante
        G.GAME.round_resets.blind_ante = G.GAME.round_resets.blind_ante - 1
        G.hand:change_size(1)
        delay(0.6)
    end,
}

reward {
    key = 'hand_discard', num = 5, pos = { x = 0, y = 1 },
    label = '+1 Hand, +1 Discard',
    text = {
        '{C:blue}+1{} hand and {C:red}+1{} discard,',
        'permanently',
    },
    use = function(self, card)
        juice(card)
        G.GAME.round_resets.hands = G.GAME.round_resets.hands + 1
        ease_hands_played(1)
        G.GAME.round_resets.discards = G.GAME.round_resets.discards + 1
        ease_discard(1)
        delay(0.6)
    end,
}

reward {
    key = 'cash', num = 6, pos = { x = 1, y = 1 },
    label = 'Gain $50',
    text = { 'Gain {C:money}$50{}' },
    use = function(self, card)
        G.E_MANAGER:add_event(Event({ trigger = 'after', delay = 0.4, func = function()
            play_sound('timpani')
            card:juice_up(0.3, 0.5)
            ease_dollars(50, true)
            return true
        end }))
        delay(0.6)
    end,
}

local function double_money_gain()
    local dollars = (G.GAME and G.GAME.dollars) or 0
    return math.max(0, math.min(dollars, 200))
end

reward {
    key = 'double_money', num = 7, pos = { x = 2, y = 1 },
    label = 'Double Your Money',
    text = {
        'Double your money,',
        'up to {C:money}+$200{}',
        '{C:inactive}(Currently {C:money}+$#1#{C:inactive}){}',
    },
    loc_vars = function(self, info_queue, card)
        return { vars = { double_money_gain() } }
    end,
    use = function(self, card)
        G.E_MANAGER:add_event(Event({ trigger = 'after', delay = 0.4, func = function()
            play_sound('timpani')
            card:juice_up(0.3, 0.5)
            ease_dollars(double_money_gain(), true)
            return true
        end }))
        delay(0.6)
    end,
}

reward {
    key = 'legendary', num = 11, pos = { x = 2, y = 2 },
    label = 'Legendary Joker',
    text = {
        'A random {C:legendary,E:1}Legendary{} Joker',
        '{C:inactive}(Must have room){}',
    },
    can_use = function(self, card)
        return G.jokers and #G.jokers.cards < G.jokers.config.card_limit
    end,
    use = function(self, card)
        G.E_MANAGER:add_event(Event({ trigger = 'after', delay = 0.4, func = function()
            play_sound('timpani')
            local joker = SMODS.create_card({
                set = 'Joker', area = G.jokers, rarity = 'Legendary', key_append = 'ntgbr_leg',
            })
            joker:add_to_deck()
            G.jokers:emplace(joker)
            check_for_unlock({ type = 'spawn_legendary' })
            card:juice_up(0.3, 0.5)
            return true
        end }))
        delay(0.6)
    end,
}

local function highlighted_joker()
    local j = G.jokers and G.jokers.highlighted and G.jokers.highlighted[1]
    if j and j.area == G.jokers and not j.removed and not j.getting_sliced then return j end
end

local function highlighted_consumable()
    local c = G.consumeables and G.consumeables.highlighted and G.consumeables.highlighted[1]
    if c and c.area == G.consumeables and not c.removed and not c.getting_sliced then return c end
end

reward {
    key = 'negative', num = 8, pos = { x = 3, y = 1 },
    label = 'Negative Joker',
    text = {
        'Choose a Joker,',
        'make it {C:dark_edition}Negative{}',
        '{C:inactive}(Highlight a Joker, then Use.{}',
        '{C:inactive}Replaces its edition){}',
    },
    loc_vars = function(self, info_queue, card)
        info_queue[#info_queue + 1] = G.P_CENTERS.e_negative
        return {}
    end,
    can_use = function(self, card)
        local j = highlighted_joker()
        return j and not (j.edition and j.edition.negative) and true or false
    end,
    use = function(self, card)
        local target = highlighted_joker()
        if not target then return end
        log('Negative: ' .. tostring(target.config.center.key))
        G.E_MANAGER:add_event(Event({ trigger = 'after', delay = 0.4, func = function()
            if target.area == G.jokers then
                target:set_edition({ negative = true }, true)
                check_for_unlock({ type = 'have_edition' })
            end
            card:juice_up(0.3, 0.5)
            return true
        end }))
        delay(0.6)
    end,
}

reward {
    key = 'duplicate', num = 10, pos = { x = 1, y = 2 },
    label = 'Duplicate a Joker',
    text = {
        'Choose a Joker,',
        'duplicate it',
        '{C:inactive}(Highlight a Joker, then Use.{}',
        '{C:inactive}Must have room. The copy{}',
        '{C:inactive}is never Negative){}',
    },
    can_use = function(self, card)
        return highlighted_joker() and #G.jokers.cards < G.jokers.config.card_limit and true or false
    end,
    use = function(self, card)
        local target = highlighted_joker()
        if not target then return end
        log('Duplicate: ' .. tostring(target.config.center.key))
        juice(card)
        G.E_MANAGER:add_event(Event({ trigger = 'after', delay = 0.2, func = function()
            if target.area ~= G.jokers then return true end
            local copy = copy_card(target, nil, nil, nil, target.edition and target.edition.negative)
            copy:start_materialize()
            copy:add_to_deck()
            if copy.edition and copy.edition.negative then copy:set_edition(nil, true) end
            G.jokers:emplace(copy)
            return true
        end }))
        delay(0.6)
    end,
}

reward {
    key = 'cons_copies', num = 15, pos = { x = 2, y = 3 },
    label = 'Copy a Consumable',
    text = {
        'Choose a held consumable,',
        'make {C:attention}3{} {C:dark_edition}Negative{} copies',
        '{C:inactive}(Highlight it, then Use){}',
    },
    loc_vars = function(self, info_queue, card)
        info_queue[#info_queue + 1] = { key = 'e_negative_consumable', set = 'Edition', config = { extra = 1 } }
        return {}
    end,
    can_use = function(self, card)
        return highlighted_consumable() and true or false
    end,
    use = function(self, card)
        local target = highlighted_consumable()
        if not target then return end
        log('Consumable copies: ' .. tostring(target.config.center.key))
        juice(card)
        for i = 1, 3 do
            G.E_MANAGER:add_event(Event({ trigger = 'after', delay = 0.25, func = function()
                if target.removed then return true end
                local copy = copy_card(target, nil)
                copy:set_edition({ negative = true }, true)
                copy:add_to_deck()
                G.consumeables:emplace(copy)
                return true
            end }))
        end
        delay(0.4)
    end,
}

local PICKERS = {}

local function rank_counts()
    local counts = {}
    for _, c in ipairs(G.playing_cards or {}) do
        if c.base and c.base.value and not SMODS.has_no_rank(c) then
            counts[c.base.value] = (counts[c.base.value] or 0) + 1
        end
    end
    return counts
end

local function hand_name(hand) return localize(hand, 'poker_hands') end

local function seal_name(seal)
    local ok, name = pcall(localize, { type = 'name_text', set = 'Other', key = string.lower(seal) .. '_seal' })
    return (ok and type(name) == 'string' and name ~= 'ERROR') and name or (seal .. ' Seal')
end

local function rank_name(rank)
    local ok, name = pcall(localize, rank, 'ranks')
    return (ok and type(name) == 'string' and name ~= 'ERROR') and name or rank
end

local function picker_status()
    local P = BR.picker
    if not P then return end
    local kind = P.spec.kind
    if kind == 'deck' then
        P.status = P.count .. ' / ' .. P.spec.max .. ' selected'
    elseif kind == 'hand' then
        local h = P.hand and G.GAME.hands[P.hand]
        P.status = h and (hand_name(P.hand) .. ': level ' .. h.level .. ' -> ' .. (h.level * 2)) or 'Pick a poker hand'
    elseif kind == 'seal_rank' then
        if P.seal and P.rank then
            P.status = seal_name(P.seal) .. ' on ' .. (P.counts[P.rank] or 0) .. ' ' .. rank_name(P.rank) .. ' cards'
        elseif P.seal then
            P.status = seal_name(P.seal) .. ': pick a rank'
        elseif P.rank then
            P.status = rank_name(P.rank) .. ': pick a seal'
        else
            P.status = 'Pick a seal and a rank'
        end
    end
end

local function picker_valid(P)
    if not P then return false end
    local kind = P.spec.kind
    if kind == 'deck' then return P.count >= P.spec.min and P.count <= P.spec.max end
    if kind == 'hand' then return P.hand ~= nil and G.GAME.hands[P.hand] ~= nil end
    if kind == 'seal_rank' then return P.seal ~= nil and P.rank ~= nil and (P.counts[P.rank] or 0) > 0 end
    return false
end

local function row_can_highlight(self, card)
    return BR.picker ~= nil
end

local function row_add(self, card, silent)
    local P = BR.picker
    local orig = card.ntgbr_orig
    if not (P and orig) or P.selected[orig] then return end
    if P.spec.max == 1 then
        for _, row in ipairs(P.rows or {}) do
            for i = #row.highlighted, 1, -1 do
                local h = row.highlighted[i]
                table.remove(row.highlighted, i)
                h:highlight(false)
            end
        end
        P.selected, P.count = {}, 0
    elseif P.count >= P.spec.max then
        card:highlight(false)
        return
    end
    self.highlighted[#self.highlighted + 1] = card
    card:highlight(true)
    P.selected[orig] = true
    P.count = P.count + 1
    picker_status()
    if not silent then play_sound('cardSlide1') end
end

local function row_remove(self, card, force)
    for i = #self.highlighted, 1, -1 do
        if self.highlighted[i] == card then
            table.remove(self.highlighted, i)
            break
        end
    end
    card:highlight(false)
    local P = BR.picker
    if not force and P and card.ntgbr_orig and P.selected[card.ntgbr_orig] then
        P.selected[card.ntgbr_orig] = nil
        P.count = P.count - 1
        picker_status()
    end
end

local function row_unhighlight_all(self) end

local function picker_rows()
    local P = BR.picker
    local by_suit, suit_order = {}, {}
    for i = #SMODS.Suit.obj_buffer, 1, -1 do
        local s = SMODS.Suit.obj_buffer[i]
        by_suit[s] = {}
        suit_order[#suit_order + 1] = s
    end
    local cards = {}
    for _, c in ipairs(G.playing_cards) do cards[#cards + 1] = c end
    table.sort(cards, function(a, b) return a:get_nominal('suit') > b:get_nominal('suit') end)
    for _, c in ipairs(cards) do
        if c.base.suit and by_suit[c.base.suit] then table.insert(by_suit[c.base.suit], c) end
    end
    local visible = {}
    for _, s in ipairs(suit_order) do
        if by_suit[s][1] then visible[#visible + 1] = s end
    end

    P.pages = math.max(1, math.ceil(#visible / 4))
    P.page = math.min(P.page or 1, P.pages)
    P.rows = {}
    local rows = {}
    for j = (P.page - 1) * 4 + 1, math.min(#visible, P.page * 4) do
        local list = by_suit[visible[j]]
        local area = CardArea(G.ROOM.T.x + 0.2 * G.ROOM.T.w / 2, G.ROOM.T.h, 6.5 * G.CARD_W, 0.6 * G.CARD_H, {
            card_limit = #list, type = 'title', view_deck = true, highlight_limit = P.spec.max,
            card_w = G.CARD_W * 0.7, draw_layers = { 'card' }, negative_info = 'playing_card',
        })
        area.can_highlight = row_can_highlight
        area.add_to_highlighted = row_add
        area.remove_from_highlighted = row_remove
        area.unhighlight_all = row_unhighlight_all
        for _, orig in ipairs(list) do
            local copy = copy_card(orig, nil, 0.7)
            copy.ntgbr_orig = orig
            copy.T.x = area.T.x + area.T.w / 2
            copy.T.y = area.T.y
            copy:hard_set_T()
            area:emplace(copy)
            if P.selected[orig] then
                area.highlighted[#area.highlighted + 1] = copy
                copy:highlight(true)
            end
        end
        P.rows[#P.rows + 1] = area
        rows[#rows + 1] = { n = G.UIT.R, config = { align = 'cm', padding = 0 }, nodes = {
            { n = G.UIT.O, config = { object = area } },
        } }
    end
    return rows
end

local function picker_body()
    local P = BR.picker
    local nodes = {
        { n = G.UIT.R, config = { align = 'cm' }, nodes = {
            { n = G.UIT.C, config = { align = 'cm', padding = 0.1, r = 0.1, colour = G.C.BLACK, emboss = 0.05 }, nodes = picker_rows() },
        } },
    }
    if P.pages > 1 then
        local options = {}
        for i = 1, P.pages do options[i] = localize('k_page') .. ' ' .. i .. '/' .. P.pages end
        nodes[#nodes + 1] = { n = G.UIT.R, config = { align = 'cm', padding = 0.05 }, nodes = {
            create_option_cycle({
                options = options, w = 4.5, cycle_shoulders = true, opt_callback = 'ntgbr_picker_page',
                current_option = P.page, colour = COBALT, no_pips = true,
                focus_args = { snap_to = true, nav = 'wide' },
            }),
        } }
    end
    return { n = G.UIT.ROOT, config = { align = 'cm', colour = G.C.CLEAR }, nodes = nodes }
end

local function idle_colour() return darken(G.C.JOKER_GREY, 0.1) end

local function visible_hands()
    local out = {}
    for _, h in ipairs(G.handlist or {}) do
        if G.GAME.hands[h] and SMODS.is_poker_hand_visible(h) then out[#out + 1] = h end
    end
    return out
end

local function level_pill(level)
    return { n = G.UIT.C, config = { align = 'cm', padding = 0.01, r = 0.1, minw = 1.3, outline = 0.8, outline_colour = G.C.WHITE,
        colour = G.C.HAND_LEVELS[math.max(0, math.min(7, level))] }, nodes = {
        { n = G.UIT.T, config = { text = localize('k_level_prefix') .. level, scale = 0.45, colour = G.C.UI.TEXT_DARK } },
    } }
end

local function hand_row(hand)
    local h = G.GAME.hands[hand]
    local level = h.level or 1
    return { n = G.UIT.R, config = { align = 'cm', padding = 0.05, r = 0.1, emboss = 0.05, hover = true, shadow = true,
        colour = idle_colour(), button = 'ntgbr_pick_hand', func = 'ntgbr_hand_row', ntgbr_hand = hand,
        on_demand_tooltip = { text = localize(hand, 'poker_hand_descriptions'), filler = { func = create_UIBox_hand_tip, args = hand } } }, nodes = {
        level_pill(level),
        { n = G.UIT.C, config = { align = 'cm', minw = 0.6 }, nodes = {
            { n = G.UIT.T, config = { text = '->', scale = 0.45, colour = G.C.UI.TEXT_LIGHT, shadow = true } },
        } },
        level_pill(level * 2),
        { n = G.UIT.C, config = { align = 'cl', minw = 4.2, maxw = 4.2 }, nodes = {
            { n = G.UIT.T, config = { text = '  ' .. hand_name(hand), scale = 0.45, colour = G.C.UI.TEXT_LIGHT, shadow = true } },
        } },
        { n = G.UIT.C, config = { align = 'cm', padding = 0.05, colour = G.C.BLACK, r = 0.1 }, nodes = {
            { n = G.UIT.C, config = { align = 'cr', padding = 0.01, r = 0.1, colour = G.C.CHIPS, minw = 1.1 }, nodes = {
                { n = G.UIT.T, config = { text = number_format(h.chips, 1000000), scale = 0.45, colour = G.C.UI.TEXT_LIGHT } },
                { n = G.UIT.B, config = { w = 0.08, h = 0.01 } },
            } },
            { n = G.UIT.T, config = { text = 'X', scale = 0.45, colour = G.C.MULT } },
            { n = G.UIT.C, config = { align = 'cl', padding = 0.01, r = 0.1, colour = G.C.MULT, minw = 1.1 }, nodes = {
                { n = G.UIT.B, config = { w = 0.08, h = 0.01 } },
                { n = G.UIT.T, config = { text = number_format(h.mult, 1000000), scale = 0.45, colour = G.C.UI.TEXT_LIGHT } },
            } },
        } },
    } }
end

local function hand_body()
    local hands = visible_hands()
    local per_col = #hands > 12 and math.ceil(#hands / 2) or #hands
    local cols = {}
    for i, hand in ipairs(hands) do
        local c = math.ceil(i / per_col)
        cols[c] = cols[c] or { n = G.UIT.C, config = { align = 'tm', padding = 0.05 }, nodes = {} }
        table.insert(cols[c].nodes, hand_row(hand))
    end
    return { n = G.UIT.C, config = { align = 'cm', padding = 0.1, r = 0.1, colour = G.C.BLACK, emboss = 0.05 }, nodes = {
        { n = G.UIT.R, config = { align = 'cm' }, nodes = cols },
    } }
end

G.FUNCS.ntgbr_hand_row = function(e)
    local P = BR.picker
    e.config.colour = (P and P.hand == e.config.ntgbr_hand) and COBALT or idle_colour()
end

G.FUNCS.ntgbr_pick_hand = function(e)
    local P = BR.picker
    if not (P and e.config.ntgbr_hand) then return end
    P.hand = e.config.ntgbr_hand
    picker_status()
end

local function seal_add(self, card, silent)
    local P = BR.picker
    if not (P and card.ntgbr_seal) then return end
    for i = #self.highlighted, 1, -1 do
        local h = self.highlighted[i]
        table.remove(self.highlighted, i)
        h:highlight(false)
    end
    self.highlighted[#self.highlighted + 1] = card
    card:highlight(true)
    P.seal = card.ntgbr_seal
    picker_status()
    if not silent then play_sound('cardSlide1') end
end

local function seal_remove(self, card, force)
    for i = #self.highlighted, 1, -1 do
        if self.highlighted[i] == card then
            table.remove(self.highlighted, i)
            break
        end
    end
    card:highlight(false)
    local P = BR.picker
    if not force and P and P.seal == card.ntgbr_seal then
        P.seal = nil
        picker_status()
    end
end

local function seal_row()
    local P = BR.picker
    local seals = {}
    for _, center in ipairs(G.P_CENTER_POOLS.Seal or {}) do
        if center.key and G.P_SEALS[center.key] then seals[#seals + 1] = center.key end
    end
    local area = CardArea(G.ROOM.T.x + 0.2 * G.ROOM.T.w / 2, G.ROOM.T.h, math.max(1, #seals) * G.CARD_W * 0.95, 0.95 * G.CARD_H, {
        card_limit = math.max(1, #seals), type = 'title', highlight_limit = 1,
        card_w = G.CARD_W * 0.8, draw_layers = { 'card' },
    })
    area.can_highlight = row_can_highlight
    area.add_to_highlighted = seal_add
    area.remove_from_highlighted = seal_remove
    area.unhighlight_all = row_unhighlight_all
    for _, key in ipairs(seals) do
        local c = Card(area.T.x + area.T.w / 2, area.T.y, G.CARD_W * 0.8, G.CARD_H * 0.8, G.P_CARDS.empty, G.P_CENTERS.c_base)
        c:set_seal(key, true)
        c.ntgbr_seal = key
        area:emplace(c)
        if P.seal == key then
            area.highlighted[#area.highlighted + 1] = c
            c:highlight(true)
        end
    end
    return { n = G.UIT.O, config = { object = area } }
end

local function rank_button(key, count)
    local live = count > 0
    local rank = SMODS.Ranks[key]
    return { n = G.UIT.C, config = { align = 'cm', padding = 0.04 }, nodes = {
        { n = G.UIT.C, config = { align = 'cm', minw = 0.8, minh = 1.0, padding = 0.05, r = 0.1, emboss = 0.05,
            hover = live, shadow = live, colour = live and idle_colour() or G.C.UI.BACKGROUND_INACTIVE,
            button = live and 'ntgbr_pick_rank' or nil, func = live and 'ntgbr_rank_button' or nil, ntgbr_rank = key }, nodes = {
            { n = G.UIT.R, config = { align = 'cm' }, nodes = {
                { n = G.UIT.T, config = { text = (rank and rank.shorthand) or key, scale = 0.5, colour = G.C.UI.TEXT_LIGHT, shadow = true } },
            } },
            { n = G.UIT.R, config = { align = 'cm' }, nodes = {
                { n = G.UIT.T, config = { text = 'x' .. count, scale = 0.32, colour = live and LIGHT or G.C.UI.TEXT_INACTIVE } },
            } },
        } },
    } }
end

local function rank_list(counts)
    local out = {}
    local buffer = SMODS.Rank.obj_buffer
    for i = #buffer, 1, -1 do
        local key = buffer[i]
        if (counts[key] or 0) > 0 or (SMODS.Ranks[key] and SMODS.add_to_pool(SMODS.Ranks[key], { suit = '' })) then
            out[#out + 1] = key
        end
    end
    return out
end

local function seal_rank_body()
    local P = BR.picker
    local buttons = {}
    for _, key in ipairs(rank_list(P.counts)) do buttons[#buttons + 1] = rank_button(key, P.counts[key] or 0) end
    return { n = G.UIT.C, config = { align = 'cm', padding = 0.1, r = 0.1, colour = G.C.BLACK, emboss = 0.05 }, nodes = {
        { n = G.UIT.R, config = { align = 'cm', padding = 0.05 }, nodes = {
            { n = G.UIT.T, config = { text = 'Seal', scale = 0.4, colour = G.C.UI.TEXT_LIGHT, shadow = true } },
        } },
        { n = G.UIT.R, config = { align = 'cm', padding = 0.05 }, nodes = { seal_row() } },
        { n = G.UIT.R, config = { align = 'cm', padding = 0.05 }, nodes = {
            { n = G.UIT.T, config = { text = 'Rank', scale = 0.4, colour = G.C.UI.TEXT_LIGHT, shadow = true } },
        } },
        { n = G.UIT.R, config = { align = 'cm', padding = 0.05 }, nodes = buttons },
    } }
end

G.FUNCS.ntgbr_rank_button = function(e)
    local P = BR.picker
    e.config.colour = (P and P.rank == e.config.ntgbr_rank) and COBALT or idle_colour()
end

G.FUNCS.ntgbr_pick_rank = function(e)
    local P = BR.picker
    if not (P and e.config.ntgbr_rank) then return end
    P.rank = e.config.ntgbr_rank
    picker_status()
end

local function text_row_light(text)
    return { n = G.UIT.R, config = { align = 'cm', padding = 0.02 }, nodes = {
        { n = G.UIT.T, config = { text = text, scale = 0.35, colour = G.C.UI.TEXT_LIGHT } },
    } }
end

local function picker_button(label, scale, minh, colour, button, func)
    return { n = G.UIT.R, config = { align = 'cm', padding = 0.05 }, nodes = {
        { n = G.UIT.C, config = { align = 'cm', minw = 2.8, minh = minh, padding = 0.1, r = 0.1, hover = true, shadow = true,
            colour = colour, button = button, func = func }, nodes = {
            { n = G.UIT.T, config = { text = label, scale = scale, colour = G.C.UI.TEXT_LIGHT, shadow = true } },
        } },
    } }
end

local function picker_definition()
    local P = BR.picker
    local info = { n = G.UIT.C, config = { align = 'cm', padding = 0.1, minw = 3.4 }, nodes = {
        { n = G.UIT.R, config = { align = 'cm', padding = 0.08 }, nodes = {
            { n = G.UIT.T, config = { text = P.spec.title, scale = 0.6, colour = G.C.WHITE, shadow = true } },
        } },
        text_row_light(P.spec.line1),
        text_row_light(P.spec.line2),
        { n = G.UIT.R, config = { align = 'cm', padding = 0.15 }, nodes = {
            { n = G.UIT.T, config = { ref_table = P, ref_value = 'status', scale = 0.45, colour = LIGHT, shadow = true } },
        } },
        picker_button('Confirm', 0.5, 0.75, G.C.UI.BACKGROUND_INACTIVE, 'ntgbr_picker_confirm', 'ntgbr_picker_can_confirm'),
        picker_button(localize('b_back'), 0.45, 0.6, G.C.ORANGE, 'ntgbr_picker_back', nil),
    } }
    local body
    if P.spec.kind == 'hand' then
        body = hand_body()
    elseif P.spec.kind == 'seal_rank' then
        body = seal_rank_body()
    else
        body = { n = G.UIT.O, config = { id = 'ntgbr_picker_body', object = UIBox {
            definition = picker_body(), config = { offset = { x = 0, y = 0 }, align = 'cm' },
        } } }
    end
    return create_UIBox_generic_options({
        no_back = true,
        outline_colour = COBALT,
        contents = {
            { n = G.UIT.R, config = { align = 'cm' }, nodes = {
                info,
                { n = G.UIT.B, config = { w = 0.2, h = 0.1 } },
                { n = G.UIT.C, config = { align = 'cm' }, nodes = { body } },
            } },
        },
    })
end

function BR.open_picker(card, spec)
    BR.picker = { card = card, spec = spec, selected = {}, count = 0, page = 1 }
    if spec.kind == 'seal_rank' then BR.picker.counts = rank_counts() end
    picker_status()
    G.SETTINGS.paused = true
    G.VIEWING_DECK = true
    G.FUNCS.overlay_menu { definition = picker_definition(), config = { no_esc = true } }
    log('Picker opened: ' .. spec.title)
end

G.FUNCS.ntgbr_picker_page = function(args)
    local P = BR.picker
    if not (P and args and args.to_key) then return end
    P.page = args.to_key
    local holder = G.OVERLAY_MENU and G.OVERLAY_MENU:get_UIE_by_ID('ntgbr_picker_body')
    if not holder then return end
    if holder.config.object then holder.config.object:remove() end
    holder.config.object = UIBox {
        definition = picker_body(), config = { offset = { x = 0, y = 0 }, align = 'cm', parent = holder },
    }
    holder.UIBox:recalculate()
end

G.FUNCS.ntgbr_picker_can_confirm = function(e)
    if picker_valid(BR.picker) then
        e.config.colour = COBALT
        e.config.button = 'ntgbr_picker_confirm'
    else
        e.config.colour = G.C.UI.BACKGROUND_INACTIVE
        e.config.button = nil
    end
end

G.FUNCS.ntgbr_picker_back = function(e)
    BR.picker = nil
    G.FUNCS.exit_overlay_menu()
    log('Picker: Back')
end

G.FUNCS.ntgbr_picker_confirm = function(e)
    local P = BR.picker
    if not picker_valid(P) then return end
    local picked = { card = P.card }
    if P.spec.kind == 'deck' then
        picked.cards = {}
        for _, c in ipairs(G.playing_cards) do
            if P.selected[c] then picked.cards[#picked.cards + 1] = c end
        end
    elseif P.spec.kind == 'hand' then
        picked.hand = P.hand
    elseif P.spec.kind == 'seal_rank' then
        picked.seal, picked.rank = P.seal, P.rank
    end
    local card = P.card
    BR.picker = nil
    G.FUNCS.exit_overlay_menu()
    if not (card and G.pack_cards and card.area == G.pack_cards) then
        log('Picker: the reward card is gone, nothing applied')
        return
    end
    BR.picked = picked
    G.FUNCS.use_card({ config = { ref_table = card } })
end

local function take_pick(card)
    local p = BR.picked
    BR.picked = nil
    if p and p.card == card then return p end
end

local function take_picks(card)
    local p = take_pick(card)
    local alive = {}
    if not (p and p.cards) then return alive end
    for _, c in ipairs(p.cards) do
        if not c.removed then
            for _, pc in ipairs(G.playing_cards) do
                if pc == c then alive[#alive + 1] = c; break end
            end
        end
    end
    return alive
end

local function describe_cards(cards)
    local names = {}
    for i, c in ipairs(cards) do
        names[i] = tostring(c.base and c.base.value) .. ' of ' .. tostring(c.base and c.base.suit)
    end
    return table.concat(names, ', ')
end

local PICKER_CAN_USE = {
    deck = function() return G.playing_cards and G.playing_cards[1] and true or false end,
    hand = function() return G.handlist and G.GAME and G.GAME.hands and true or false end,
    seal_rank = function()
        for _, n in pairs(rank_counts()) do if n > 0 then return true end end
        return false
    end,
}

local function picker_reward(def)
    def.picker.kind = def.picker.kind or 'deck'
    PICKERS['c_ntgbr_' .. def.key] = def.picker
    local can = PICKER_CAN_USE[def.picker.kind]
    def.can_use = function(self, card) return can() end
    reward(def)
end
local deck_reward = picker_reward

deck_reward {
    key = 'remove', num = 13, pos = { x = 0, y = 3 },
    label = 'Remove Cards',
    text = {
        'Choose up to {C:attention}5{} cards,',
        'remove them from your deck',
        '{C:inactive}(Use opens your deck){}',
    },
    picker = { min = 1, max = 5, title = 'Remove Cards', line1 = 'Choose up to 5 cards', line2 = 'to remove from your deck' },
    use = function(self, card)
        local picks = take_picks(card)
        if not picks[1] then
            log('Remove Cards: nothing picked')
            return
        end
        log('Remove Cards: ' .. describe_cards(picks))
        for i, c in ipairs(picks) do
            if c.area ~= G.play then draw_card(c.area, G.play, i * 100 / #picks, 'up', nil, c, 0.08) end
        end
        G.E_MANAGER:add_event(Event({ trigger = 'after', delay = 0.6, func = function()
            play_sound('tarot1')
            card:juice_up(0.3, 0.5)
            SMODS.destroy_cards(picks, nil, true)
            for _, c in ipairs(picks) do
                if not c.getting_sliced and c.area == G.play then draw_card(G.play, G.deck, 50, 'up', nil, c) end
            end
            return true
        end }))
        delay(0.6)
    end,
}

deck_reward {
    key = 'copies', num = 14, pos = { x = 1, y = 3 },
    label = 'Copy a Card',
    text = {
        'Choose a card,',
        'make {C:attention}3{} copies',
        '{C:inactive}(Use opens your deck){}',
    },
    picker = { min = 1, max = 1, title = 'Copy a Card', line1 = 'Choose a card', line2 = 'to make 3 copies of' },
    use = function(self, card)
        local orig = take_picks(card)[1]
        if not orig then
            log('Copy a Card: nothing picked')
            return
        end
        log('Copy a Card: ' .. describe_cards({ orig }))
        if orig.area ~= G.play then draw_card(orig.area, G.play, 50, 'up', nil, orig, 0.1) end
        local shown = { orig }
        G.E_MANAGER:add_event(Event({ trigger = 'after', delay = 0.4, func = function()
            play_sound('tarot1')
            card:juice_up(0.3, 0.5)
            local new_cards = {}
            for i = 1, 3 do
                G.playing_card = (G.playing_card and G.playing_card + 1) or 1
                local c = copy_card(orig, nil, nil, G.playing_card)
                c:add_to_deck()
                G.deck.config.card_limit = G.deck.config.card_limit + 1
                table.insert(G.playing_cards, c)
                G.play:emplace(c)
                c:start_materialize(nil, i > 1)
                new_cards[#new_cards + 1] = c
                shown[#shown + 1] = c
            end
            playing_card_joker_effects(new_cards)
            return true
        end }))
        delay(0.8)
        G.E_MANAGER:add_event(Event({ func = function()
            for i, c in ipairs(shown) do
                if c.area == G.play then draw_card(G.play, G.deck, i * 100 / #shown, 'up', nil, c, 0.08) end
            end
            return true
        end }))
    end,
}

picker_reward {
    key = 'double_level', num = 4, pos = { x = 3, y = 0 },
    label = 'Double a Hand Level',
    text = {
        'Choose a poker hand,',
        'double its level',
        '{C:inactive}(Use opens your poker hands){}',
    },
    picker = { kind = 'hand', title = 'Double a Level', line1 = 'Choose a poker hand', line2 = 'to double its level' },
    use = function(self, card)
        local pick = take_pick(card)
        local hand = pick and pick.hand
        if not (hand and G.GAME.hands[hand]) then
            log('Double a Hand Level: nothing picked')
            return
        end
        local amount = G.GAME.hands[hand].level
        log('Double a Hand Level: ' .. hand .. ' from ' .. amount .. ' to ' .. (amount * 2))
        level_up_hand(card, hand, nil, amount)
    end,
}

picker_reward {
    key = 'seal_rank', num = 12, pos = { x = 3, y = 2 },
    label = 'Seal a Rank',
    text = {
        'Choose a seal and a rank:',
        'every card of that rank gets it',
        '{C:inactive}(Replaces any seal.{}',
        '{C:inactive}Stone Cards have no rank){}',
    },
    picker = { kind = 'seal_rank', title = 'Seal a Rank', line1 = 'Choose a seal and a rank', line2 = 'Every card of that rank gets it' },
    use = function(self, card)
        local pick = take_pick(card)
        if not (pick and pick.seal and pick.rank and G.P_SEALS[pick.seal]) then
            log('Seal a Rank: nothing picked')
            return
        end
        local targets = {}
        for _, c in ipairs(G.playing_cards) do
            if c.base and c.base.value == pick.rank and not SMODS.has_no_rank(c) then targets[#targets + 1] = c end
        end
        log('Seal a Rank: ' .. pick.seal .. ' on ' .. #targets .. ' x ' .. pick.rank)
        if not targets[1] then return end
        for i, c in ipairs(targets) do
            if c.area ~= G.play then draw_card(c.area, G.play, i * 100 / #targets, 'up', nil, c, 0.05) end
        end
        G.E_MANAGER:add_event(Event({ trigger = 'after', delay = 0.4, func = function()
            play_sound('tarot1')
            card:juice_up(0.3, 0.5)
            return true
        end }))
        for _, c in ipairs(targets) do
            G.E_MANAGER:add_event(Event({ trigger = 'after', delay = 0.12, func = function()
                c:set_seal(pick.seal, nil, true)
                return true
            end }))
        end
        delay(0.5)
        G.E_MANAGER:add_event(Event({ func = function()
            for i, c in ipairs(targets) do
                if c.area == G.play then draw_card(G.play, G.deck, i * 100 / #targets, 'up', nil, c, 0.05) end
            end
            return true
        end }))
    end,
}

local function queue_sub(kind)
    local st = run_state()
    table.insert(st.queue, 1, { kind = kind })
    BR.saved = false
    log('Sub-pack queued: ' .. kind)
end

local function available_vouchers()
    local pool = get_current_pool('Voucher')
    local skip = {}
    local upcoming = G.GAME.current_round and G.GAME.current_round.voucher
    if type(upcoming) == 'table' then
        for _, k in ipairs(upcoming) do skip[k] = true end
    elseif type(upcoming) == 'string' then
        skip[upcoming] = true
    end
    local out, seen = {}, {}
    for _, k in ipairs(pool) do
        if k ~= 'UNAVAILABLE' and G.P_CENTERS[k] and not G.GAME.used_vouchers[k] and not skip[k] and not seen[k] then
            out[#out + 1] = k
            seen[k] = true
        end
    end
    return out
end

local function roll_vouchers(n)
    local pool = available_vouchers()
    local out = {}
    while #out < n and #pool > 0 do
        local key, idx = pseudorandom_element(pool, pseudoseed('ntgbr_vouchers'))
        out[#out + 1] = key
        table.remove(pool, idx)
    end
    return out
end

reward {
    key = 'vouchers', num = 1, pos = { x = 0, y = 0 },
    label = 'See 3 Vouchers',
    text = {
        'See {C:attention}3{} Vouchers,',
        'choose {C:attention}1{}',
        "{C:inactive}(Never the shop's own Voucher){}",
    },
    can_use = function(self, card)
        return available_vouchers()[1] ~= nil
    end,
    use = function(self, card)
        juice(card)
        queue_sub('vouchers')
    end,
}

reward {
    key = 'rares', num = 9, pos = { x = 0, y = 2 },
    label = 'See 5 Rare Jokers',
    text = {
        'See {C:attention}5{} {C:red}Rare{} Jokers,',
        'choose {C:attention}1{}',
        '{C:inactive}(Must have room to take one){}',
    },
    use = function(self, card)
        juice(card)
        queue_sub('rares')
    end,
}

local function wrap_use_card()
    if BR.use_card_wrapped then return end
    BR.use_card_wrapped = true
    local ref_use_card = G.FUNCS.use_card
    G.FUNCS.use_card = function(e, mute, nosave)
        local card = e and e.config and e.config.ref_table
        local spec = card and card.config and card.config.center and PICKERS[card.config.center.key]
        if spec and G.pack_cards and card.area == G.pack_cards and not (BR.picked and BR.picked.card == card) then
            e.disable_button = nil
            BR.open_picker(card, spec)
            return
        end
        return ref_use_card(e, mute, nosave)
    end
end

table.sort(BR.order, function(a, b) return BR.num[a] < BR.num[b] end)

local function boss_pack(def)
    SMODS.Booster {
        key = def.key,
        kind = 'BossReward',
        name = def.name,
        atlas = 'rewards',
        pos = { x = 3, y = 3 },
        config = def.config,
        cost = 0,
        weight = 0,
        unlocked = true,
        discovered = true,
        no_collection = true,
        draw_hand = false,
        loc_txt = {
            name = 'Boss Reward',
            text = { def.text },
            group_name = 'Boss Reward',
        },
        in_pool = function(self, args) return false end,
        create_card = def.create_card,
        ease_background_colour = function(self)
            ease_colour(G.C.DYN_UI.MAIN, COBALT)
            ease_background_colour({ new_colour = COBALT, special_colour = G.C.BLACK, contrast = 2 })
        end,
        particles = function(self)
            G.booster_pack_sparkles = Particles(1, 1, 0, 0, {
                timer = 0.015,
                scale = 0.2,
                initialize = true,
                lifespan = 1,
                speed = 1.1,
                padding = -1,
                attach = G.ROOM_ATTACH,
                colours = { G.C.WHITE, LIGHT, COBALT },
                fill = true,
            })
            G.booster_pack_sparkles.fade_alpha = 1
            G.booster_pack_sparkles:fade(1, 0)
        end,
    }
end

boss_pack {
    key = 'menu',
    name = 'Boss Reward Pack',
    config = { extra = 3, choose = 1 },
    text = 'Choose {C:attention}#1#{} of {C:attention}#2#{} rewards',
    create_card = function(self, card, i)
        local offers = BR.open and BR.open.offers or {}
        return {
            key = offers[i] or BR.order[1],
            area = G.pack_cards,
            skip_materialize = true,
            no_edition = true,
        }
    end,
}

boss_pack {
    key = 'vouchers',
    name = 'Boss Reward Vouchers',
    config = { extra = 3, choose = 1 },
    text = 'Choose {C:attention}#1#{} of {C:attention}#2#{} Vouchers',
    create_card = function(self, card, i)
        local offers = BR.open and BR.open.offers or {}
        return {
            key = offers[i] or offers[#offers] or 'v_blank',
            area = G.pack_cards,
            skip_materialize = true,
            no_edition = true,
        }
    end,
}

boss_pack {
    key = 'rares',
    name = 'Boss Reward Rare Jokers',
    config = { extra = 5, choose = 1 },
    text = 'Choose {C:attention}#1#{} of {C:attention}#2#{} Rare Jokers',
    create_card = function(self, card, i)
        return {
            set = 'Joker',
            rarity = 'Rare',
            area = G.pack_cards,
            skip_materialize = true,
            key_append = 'ntgbr_rare',
        }
    end,
}

function BR.roll_offers()
    local pool = {}
    for _, k in ipairs(BR.order) do pool[#pool + 1] = k end
    local offers = {}
    while #offers < 3 and #pool > 0 do
        local key, idx = pseudorandom_element(pool, pseudoseed('ntgbr_menu'))
        offers[#offers + 1] = key
        table.remove(pool, idx)
    end
    return offers
end

local function describe(offers)
    local names = {}
    for i, k in ipairs(offers) do names[i] = BR.label[k] or k end
    return table.concat(names, ', ')
end

function BR.enqueue(offers)
    local st = run_state()
    st.queue[#st.queue + 1] = { offers = offers }
    BR.saved = false
    log('Menu queued: ' .. describe(offers))
end

local function open_booster(center_key, size)
    local card = Card(G.play.T.x + G.play.T.w / 2 - G.CARD_W * 1.27 / 2,
        G.play.T.y + G.play.T.h / 2 - G.CARD_H * 1.27 / 2, G.CARD_W * 1.27, G.CARD_H * 1.27,
        G.P_CARDS.empty, G.P_CENTERS[center_key], { bypass_discovery_center = true, bypass_discovery_ui = true })
    card.cost = 0
    card.from_tag = true
    if size then card.ability.extra = size end

    G.CONTROLLER.locks.ntgbr_open = true
    G.E_MANAGER:add_event(Event({
        trigger = 'after', delay = 0.6, blocking = false, blockable = false, no_delete = true,
        func = function()
            G.CONTROLLER.locks.ntgbr_open = nil
            return true
        end,
    }))

    G.FUNCS.use_card({ config = { ref_table = card } }, nil, true)
    card:start_materialize()
end

local function pack_open()
    return G.booster_pack or (G.pack_cards and not G.pack_cards.REMOVED)
end

local function shop_is_idle()
    return G.STATE == G.STATES.SHOP and G.STATE_COMPLETE
        and G.shop and not G.shop.alignment.offset.py
        and not pack_open()
        and BR.shop_ready and BR.saved
        and not G.SETTINGS.paused
        and not G.CONTROLLER.locked
        and not G.CONTROLLER.is_cursor_down
        and not G.CONTROLLER.locks.toggle_shop
        and not (G.GAME.STOP_USE and G.GAME.STOP_USE > 0)
end

function BR.pending()
    local st = G.GAME and G.GAME.ntgbr
    return cfg.enabled and not BR.open and st and st.queue and st.queue[1] and true or false
end

local function ready_before_shop()
    return G.STATE == G.STATES.SHOP and not G.STATE_COMPLETE
        and not G.shop
        and not pack_open()
        and not G.SETTINGS.paused
        and not G.CONTROLLER.locked
        and not G.CONTROLLER.is_cursor_down
        and not (G.GAME.STOP_USE and G.GAME.STOP_USE > 0)
end

local SUBPACKS = {
    vouchers = {
        booster = 'p_ntgbr_vouchers',
        open = function()
            local offers = roll_vouchers(3)
            return offers, #offers - ((G.GAME.modifiers or {}).booster_size_mod or 0), offers[1] ~= nil
        end,
    },
    rares = {
        booster = 'p_ntgbr_rares',
        open = function() return nil, nil, true end,
    },
}

function BR.open_next()
    local st = run_state()
    local entry = st.queue[1]
    if not entry then return false end

    if entry.kind then
        local sub = SUBPACKS[entry.kind]
        local offers, size, ok
        if sub then offers, size, ok = sub.open() end
        if not ok then
            table.remove(st.queue, 1)
            BR.saved = false
            log('Dropped a sub-pack that cannot open: ' .. tostring(entry.kind))
            return false
        end
        BR.open = { kind = entry.kind, offers = offers }
        log('Opening sub-pack: ' .. entry.kind .. (offers and (' (' .. table.concat(offers, ', ') .. ')') or ''))
        open_booster(sub.booster, size)
        return true
    end

    local offers = {}
    for i, k in ipairs(entry.offers or {}) do
        if G.P_CENTERS[k] then offers[#offers + 1] = k end
    end
    if not offers[1] then
        table.remove(st.queue, 1)
        BR.saved = false
        log('Dropped a queued menu with no known rewards')
        return false
    end

    BR.open = { offers = offers, resolved = false }
    log('Opening menu: ' .. describe(offers))
    wrap_use_card()
    open_booster('p_ntgbr_menu', #offers - ((G.GAME.modifiers or {}).booster_size_mod or 0))
    return true
end

function BR.try_open()
    if BR.pending() and shop_is_idle() then BR.open_next() end
end

function BR.take(center_key)
    if not (BR.open and not BR.open.kind and not BR.open.resolved) then return end
    BR.open.resolved = true
    local st = run_state()
    table.remove(st.queue, 1)
    BR.saved = false
    log('Taken: ' .. (BR.label[center_key] or center_key))
end

local ref_end_consumeable = G.FUNCS.end_consumeable
G.FUNCS.end_consumeable = function(e, delayfac)
    BR.picked = nil
    if BR.open then
        if BR.open.kind then
            local st = run_state()
            table.remove(st.queue, 1)
            BR.saved = false
            log('Sub-pack closed: ' .. BR.open.kind)
        elseif not BR.open.resolved then
            local st = run_state()
            table.remove(st.queue, 1)
            BR.saved = false
            log('Skipped: ' .. describe(BR.open.offers))
        end
        BR.open = nil
    end
    return ref_end_consumeable(e, delayfac)
end

local ref_add_round_eval_row = add_round_eval_row
function add_round_eval_row(config)
    if not (config and config.name == 'bottom' and BR.pending()) then
        return ref_add_round_eval_row(config)
    end
    local scale = 0.9
    delay(0.4)
    G.E_MANAGER:add_event(Event({
        trigger = 'before', delay = 0.5,
        func = function()
            UIBox {
                definition = { n = G.UIT.ROOT, config = { align = 'cm', colour = G.C.CLEAR }, nodes = {
                    { n = G.UIT.R, config = { id = 'cash_out_button', align = 'cm', padding = 0.1, minw = 7, r = 0.15,
                        colour = COBALT, shadow = true, hover = true, one_press = true, button = 'cash_out',
                        focus_args = { snap_to = true } }, nodes = {
                        { n = G.UIT.C, config = { align = 'cm' }, nodes = {
                            { n = G.UIT.R, config = { align = 'cm' }, nodes = {
                                { n = G.UIT.T, config = { text = localize('b_cash_out') .. ': ', scale = 1, colour = G.C.UI.TEXT_LIGHT, shadow = true } },
                                { n = G.UIT.T, config = { text = localize('$') .. format_ui_value(config.dollars), scale = 1.2 * scale, colour = G.C.WHITE, shadow = true, juice = true } },
                            } },
                            { n = G.UIT.R, config = { align = 'cm' }, nodes = {
                                { n = G.UIT.T, config = { text = '+ Boss Reward', scale = 0.45, colour = G.C.WHITE, shadow = true } },
                            } },
                        } },
                    } },
                } },
                config = { align = 'tmi', offset = { x = 0, y = 0.25 }, major = G.round_eval },
            }
            G.GAME.current_round.dollars = config.dollars
            play_sound('coin6', config.pitch or 1)
            G.VIBRATION = G.VIBRATION + 1
            return true
        end,
    }))
end

THIS_MOD.calculate = function(self, context)
    if not cfg.enabled then return end
    if context.end_of_round and context.main_eval and not context.individual and not context.repetition then
        if context.beat_boss then
            BR.enqueue(BR.roll_offers())
        end
    elseif context.starting_shop then
        BR.shop_ready = true
    end
end

local ref_update_shop = Game.update_shop
function Game:update_shop(dt)
    if BR.deferred_shop and BR.saved and not BR.open and not pack_open() then
        BR.deferred_shop = false
        G.STATE_COMPLETE = false
    end

    local restoring = G.load_shop_jokers or G.load_shop_vouchers or G.load_shop_booster
    if not G.STATE_COMPLETE and not G.shop and not restoring and BR.pending() then
        BR.shop_ready = false
        if ready_before_shop() and BR.open_next() then
            BR.deferred_shop = true
        end
        return
    end

    if not G.STATE_COMPLETE then
        BR.shop_ready = false
        BR.shop_loading = (G.load_shop_jokers or G.load_shop_vouchers or G.load_shop_booster) and true or false
        if not BR.shop_loading then BR.saved = false end
    end
    local ret = ref_update_shop(self, dt)
    if BR.shop_loading and not (G.load_shop_jokers or G.load_shop_vouchers or G.load_shop_booster) then
        BR.shop_loading = false
        BR.shop_ready = true
    end
    BR.try_open()
    return ret
end

local ref_save_run = save_run
function save_run(...)
    local ret = ref_save_run(...)
    if G.STATE == G.STATES.SHOP then BR.saved = true end
    return ret
end

local ref_start_run = Game.start_run
function Game:start_run(args)
    BR.open = nil
    BR.shop_ready = false
    BR.shop_loading = false
    BR.deferred_shop = false
    BR.picker = nil
    BR.picked = nil
    wrap_use_card()
    local ret = ref_start_run(self, args)
    run_state()
    G.GAME.bossreward_rate = G.GAME.bossreward_rate or 0
    BR.saved = (G.STATE == G.STATES.SHOP)
    return ret
end

local function text_row(text, scale)
    return {
        n = G.UIT.R,
        config = { align = 'cm', padding = 0.05 },
        nodes = { { n = G.UIT.T, config = { text = text, scale = scale or 0.32, colour = G.C.UI.TEXT_LIGHT } } },
    }
end

THIS_MOD.config_tab = function()
    return {
        n = G.UIT.ROOT,
        config = { align = 'cm', padding = 0.1, colour = G.C.CLEAR },
        nodes = {
            { n = G.UIT.R, config = { align = 'cm', padding = 0.05 }, nodes = {
                create_toggle({ label = 'Enable Boss Rewards', ref_table = cfg, ref_value = 'enabled' }),
            } },
            text_row('After every Boss Blind, Cash Out opens a pack of three rewards. Choose one.'),
        },
    }
end
