-- configuraれせれこo
board_size = 6
max_stack = 3
deck_max = 15 -- teto do deck: comprar nunca passa disso

-- modelo tetromino: o model e' particionado em 9 zonas conexas de 4
-- celulas (tetrominos). a unica renda do jogo e' replicar uma zona
-- inteira no board (4 topos corretos) = zone_pts pontos, uma unica vez
-- por zona. valor calibrado por simulacao (report/modelo-tetromino.md):
-- com o premio pago 1x, 6 pts reproduz o perfil-alvo (~20% de vitoria
-- do bot estrategico, derrotas divididas entre deck 0 e travamento)
zone_count = 9
zone_pts = 6

-- combos (bonus percentuais sobre a pontuacao de zona):
-- peca perfeita = todos os tiles da peca batem com o modelo nas celulas
-- onde ela caiu -> arma +combo_perfect_pct sobre a PROXIMA pontuacao
-- (nao acumula: armar de novo nao soma; consome ao pontuar)
combo_perfect_pct = 0.5
-- corrente = completar zona em jogadas seguidas (comprar quebra a
-- corrente) -> +combo_chain_pct na pontuacao da segunda em diante.
-- evento raro na pratica (medido em simulacao), por isso dobra
combo_chain_pct = 1

-- mapeamento explicito: cor da zona no modelo -> tipo de tile exigido
-- (indice = valor em zones[x][y], valor = tile que satisfaz a zona)
-- o sprite do modelo e' sempre 16 + zone_to_tile[...], entao a arte
-- do sprite n e do sprite 16+n precisam ser o mesmo tile
zone_to_tile = {1, 2, 3, 4}

state_title    = 0
state_game     = 1

ui = {
    -- score
    score = { x = 10, y = 6 },
    -- contador de tiles
    tiles = { x = 72, y = 6 },
    -- modelo (title)
    model = {
        text_x = 10, text_y = 16,
        x = 10, y = 42, gap = 5
    },
    -- tabuleiro principal
    board = {
        x = 72, y = 32, gap = 8
    },
    -- mao (title)
    hand = {
        text_x = 14, text_y = 74,
        x = 20, y = 96, gap = 20
    }
}

-- inicializaれせれこo
function _init()
    game_state = state_title

    shapes = {
        {{0,0},{0,1},{0,2},{0,3}}, -- i
        {{0,0},{1,0},{0,1},{1,1}}, -- o
        {{0,0},{1,0},{2,0},{1,1}}, -- t
        {{0,1},{0,2},{1,0},{1,1}}  -- s
    }

    -- autoplay (modo demo): o jogo joga sozinho com os perfis do simulador
    autoplay = false
    ap_profile = "random"
    ap_plan = nil
    ap_wait = 0
    ap_ended = false

    reset_game()
    music(0) -- inicia o pattern 00 da mれむsica em loop

    menuitem(1,"comprar tile",buy_piece_deck)
    menuitem(2,"autoplay",ap_toggle)
end

-- prepara a partida
function reset_game()
    board = {}

    -- cria o tabuleiro
    for x=1,board_size do
        board[x]={}
        for y=1,board_size do
            board[x][y]={}
        end
    end

    -- cria o modelo particionado em tetrominos
    gen_model()

    score = 5
    deck_count = 15
    cx = 3
    cy = 3

    game_won = false
    game_lost = false
    shake_amount = 0
    error_timer = 0 -- novo: controla o piscar vermelho de erro

    -- estado dos combos
    combo_perfect_armed = false
    zones_prev_move = 0 -- zonas completadas na jogada anterior (corrente)
    combo_msg = nil
    combo_msg_timer = 0
    combo_perfect_count = 0 -- estatisticas da partida (usadas no simulador)
    combo_chain_count = 0

    hand = {}
    particles = {} -- novo: lista para guardar as particulas da lixeira
    fill_hand()

    selected_idx = 1
    prev_z = false
    z_cycled = false
    trash_mode = false
end

-- ==========================================
-- modelo tetromino
-- ==========================================

-- particiona o 6x6 em 9 regioes conexas de 4 celulas (tetrominos livres)
-- por crescimento de regiao: semeia na primeira celula livre e cresce
-- pela fronteira ate 4 celulas. se uma zona ficar sem fronteira, tenta
-- a particao inteira de novo (converge em poucas tentativas no 6x6).
function gen_partition()
    local dirs = {{-1,0},{1,0},{0,-1},{0,1}}
    while true do
        local grid = {}
        for x=1,board_size do
            grid[x] = {}
            for y=1,board_size do grid[x][y] = 0 end
        end

        local ok = true
        for zi=1,zone_count do
            -- semente: primeira celula livre
            local sx, sy = nil, nil
            for x=1,board_size do
                for y=1,board_size do
                    if grid[x][y] == 0 and sx == nil then
                        sx, sy = x, y
                    end
                end
            end
            if sx == nil then ok = false break end

            grid[sx][sy] = zi
            local region = {{sx, sy}}
            while #region < 4 do
                -- fronteira: celulas livres vizinhas da regiao
                local frontier, seen = {}, {}
                for i=1,#region do
                    for d=1,4 do
                        local nx = region[i][1] + dirs[d][1]
                        local ny = region[i][2] + dirs[d][2]
                        if nx >= 1 and nx <= board_size
                           and ny >= 1 and ny <= board_size
                           and grid[nx][ny] == 0 then
                            local key = nx*16 + ny
                            if not seen[key] then
                                seen[key] = true
                                add(frontier, {nx, ny})
                            end
                        end
                    end
                end
                if #frontier == 0 then ok = false break end
                local pick = frontier[flr(rnd(#frontier))+1]
                grid[pick[1]][pick[2]] = zi
                add(region, pick)
            end
            if not ok then break end
        end

        if ok then return grid end
    end
end

-- monta o modelo: particao + uma cor por zona
-- zones[x][y] continua guardando a cor alvo da celula (pontuacao,
-- vitoria e desenho seguem lendo dela via zone_to_tile)
function gen_model()
    zone_grid = gen_partition()
    zone_color = {}
    zone_cells = {}
    zone_paid = {} -- pagamento e' permanente (1x por partida, anti-farm)

    zones = {}

    for zi=1,zone_count do
        zone_color[zi] = flr(rnd(4)) + 1
        zone_cells[zi] = {}
        zone_paid[zi] = false
    end

    for x=1,board_size do
        zones[x] = {}
        for y=1,board_size do
            local zi = zone_grid[x][y]
            zones[x][y] = zone_color[zi]
            add(zone_cells[zi], {x, y})
        end
    end
end

-- a zona esta' replicada AGORA no board? (estado vivo — e' isso que o
-- contorno branco do model mostra; destruir uma peca da zona apaga a
-- marcacao na hora)
function zone_complete(zi)
    local cells = zone_cells[zi]
    for i=1,#cells do
        local stack = board[cells[i][1]][cells[i][2]]
        if #stack == 0 or stack[#stack] ~= zone_to_tile[zone_color[zi]] then
            return false
        end
    end
    return true
end

-- paga zone_pts na primeira vez que cada zona e' replicada no board
-- (zone_paid e' permanente: recompletar nao paga de novo — evita o farm
-- de quebrar e recompletar a mesma zona; a marcacao visual, essa sim,
-- e' viva — ver zone_complete).
-- aplica os combos sobre o premio e devolve quantas zonas pagaram
-- nesta jogada (usado pela corrente).
function award_zones()
    local n = 0
    for zi=1,zone_count do
        if not zone_paid[zi] and zone_complete(zi) then
            zone_paid[zi] = true
            n += 1
        end
    end

    if n > 0 then
        local base = n * zone_pts
        local mult = 1

        -- peca perfeita armada: bonus na proxima pontuacao (esta)
        if combo_perfect_armed then
            mult += combo_perfect_pct
            combo_perfect_count += 1
        end
        -- corrente: tambem completou zona na jogada anterior
        if zones_prev_move > 0 then
            mult += combo_chain_pct
            combo_chain_count += 1
        end

        local pts = flr(base * mult)
        score += pts

        if mult > 1 then
            combo_msg = "combo! +"..(pts - base)
            combo_msg_timer = 45
            sfx(0)
        end
    end

    -- consumido ao pontuar (e nao acumula enquanto armado)
    if n > 0 then combo_perfect_armed = false end

    return n
end

-- ==========================================
-- loop principal pico-8
-- ==========================================
function _update()
    if game_state == state_title then
        update_title()
    elseif game_state == state_game then
        update_game()
    end
end

function _draw()
    if game_state == state_title then
        draw_title()
    elseif game_state == state_game then
        draw_game()
    end
end

-- ==========================================
-- tela inicial
-- ==========================================
function update_title()
    if autoplay or btnp(4) or btnp(5) then
        reset_game()
        if autoplay then ap_new_match() end
        game_state = state_game
    end
end

function draw_title()
    cls()
    
    -- configuraれせれこo da animaれせれこo
    local num_frames = 3   -- quantos frames de desenho vocれち fez no mapa
    local velocidade = 2   -- velocidade da animaれせれこo (nれむmeros maiores = mais rれくpido)
    
    -- cれくlculo do frame atual (resulta em 0, 1 ou 2 de forma cれとclica)
    local frame_atual = flr(time() * velocidade) % num_frames
    
    -- cれくlculo da coordenada x real
    -- se frame for 0 -> 0 * 16 = coluna 0
    -- se frame for 1 -> 1 * 16 = coluna 16
    -- se frame for 2 -> 2 * 16 = coluna 32
    local mapa_x = frame_atual * 16
    local mapa_y = 32 -- o seu y fixo onde a animaれせれこo estれく desenhada
    
    -- desenha o frame correto na tela
    map(mapa_x, mapa_y, 0, 0, 16, 16)
    print_pub("odd press", 120, 1)
    
    -- texto de start piscando
    if time()%1<0.5 then
        print_start("press ❎ to start", 100, 1)
    end
end

-- centralizar o "press x to start"
function print_start(texto, y, cor)
    -- #texto pega o numero de letras da frase
    local x = 64 - (#texto * 2)
    print(texto, x, y, cor)
end

-- centralizar o "press x to start"
function print_pub(texto, y, cor)
    -- #texto pega o numero de letras da frase
    local x = 64 - (#texto * 2)
    print(texto, x, y, cor)
end

-- ==========================================
-- jogo (logica)
-- ==========================================
function update_game()
    -- atualiza efeitos visuais (tremor, erro e particulas)
    shake_amount -= 0.2
    if shake_amount < 0 then shake_amount = 0 end
    
    if error_timer > 0 then error_timer -= 1 end
    if combo_msg_timer > 0 then combo_msg_timer -= 1 end

    for p in all(particles) do
        p.x += p.vx
        p.y += p.vy
        p.life -= 1
        if p.life <= 0 then del(particles, p) end
    end

    if game_won or game_lost then
        -- no autoplay: pausa dramatica e ja emenda a proxima partida
        if autoplay then
            if not ap_ended then
                ap_ended = true
                ap_wait = 90
            end
            ap_wait -= 1
            if ap_wait <= 0 then
                reset_game()
                ap_new_match()
                music(0)
            end
            return
        end
        -- volta ao title sem re-registrar menuitem nem re-rodar setup
        if btnp(4) or btnp(5) then
            reset_game()
            game_state = state_title
            music(0)
        end
        return
    end

    -- autoplay assume o controle no lugar da entrada do jogador
    if autoplay then
        ap_update()
        return
    end

    if #hand == 0 then return end
    
    local z_pressed = btn(4)
    
    if z_pressed then
        if btnp(0) then 
            selected_idx -= 1
            if selected_idx < 1 then selected_idx = #hand end
            z_cycled = true 
            sfx(0)
        end
        if btnp(1) then 
            selected_idx += 1
            if selected_idx > #hand then selected_idx = 1 end
            z_cycled = true 
            sfx(0)
        end
        if btnp(2) then 
            buy_piece_deck()
            z_cycled = true
        end
        if btnp(3) then 
            if score >= 1 or trash_mode then
                trash_mode = not trash_mode
                z_cycled = true
                sfx(0)
            end
        end
    else
        if prev_z and not z_cycled and not trash_mode then
            rotate_piece()
        end
        z_cycled = false
        
        if btnp(0) then cx = max(1, cx-1) end
        if btnp(1) then cx = min(board_size, cx+1) end
        if btnp(2) then cy = max(1, cy-1) end
        if btnp(3) then cy = min(board_size, cy+1) end
    end
    prev_z = z_pressed
    
    if trash_mode and score < 1 then trash_mode = false end
    
    -- botao de acao (x)
    if btnp(5) then
        if trash_mode then
            local stack = board[cx][cy]
            if #stack > 0 and score >= 1 then
                -- deduz o ponto antes de destruir
                score -= 1 
                
                deli(stack, #stack) 
                
                -- melhoria: aumentei o tremor para dar "peso" a destruicao
                shake_amount = 3
                sfx(3)
                spawn_particles(ui.board.x + (cx-1)*ui.board.gap, ui.board.y + (cy-1)*ui.board.gap)
                
                check_win_condition()
                check_game_over()
            else
                -- erro ao tentar apagar espaれせo vazio
                error_timer = 10
                sfx(2)
            end
        else
            if can_place(cx, cy) then
                place_piece(cx, cy)
            else
                -- erro ao tentar colocar peca em local invalido
                error_timer = 10
                sfx(2) -- idealmente um som mais grave
            end
        end
    end
end

-- ==========================================
-- jogo (desenho)
-- ==========================================
function draw_game()
    if shake_amount > 0 then
        local sx = flr(rnd(shake_amount*2) - shake_amount)
        local sy = flr(rnd(shake_amount*2) - shake_amount)
        camera(sx, sy)
    else
        camera(0, 0)
    end

    cls(0)
    map(0, 0, 0, 0, 16, 16)
    
    print("score: "..score, 10, 12, 1)
    print("tiles: "..deck_count, 72, 12, 1)

    -- feedback de combo: aviso recente > bonus armado
    if combo_msg_timer > 0 and combo_msg then
        print(combo_msg, 10, 19, 9)
    elseif combo_perfect_armed then
        print("+"..(combo_perfect_pct*100).."% next", 10, 19, 9)
    end
    print("model", 10, 30, 1)
    print("hand", 10, 86, 1)
    
    local mini_x, mini_y = ui.model.x, ui.model.y
    local mini_gap = ui.model.gap
    local main_x, main_y = ui.board.x, ui.board.y                   
    local main_gap = ui.board.gap
    
    -- desenha as celulas do modelo (sem contorno individual)
    for x=1, board_size do
        for y=1, board_size do
            local px = mini_x + (x-1)*mini_gap
            local py = mini_y + (y-1)*mini_gap
            local spr_id = 16 + zone_to_tile[zones[x][y]]
            local sx_m = (spr_id % 16) * 8
            local sy_m = flr(spr_id / 16) * 8

            sspr(sx_m, sy_m, 8, 8, px, py, 5, 5)
        end
    end

    -- contorno dos tetrominos do modelo: linha na borda de cada celula
    -- cujo vizinho pertence a outra zona (ou e' o limite do tabuleiro).
    -- branco = zona replicada AGORA no board (estado vivo: destruir uma
    -- peca da zona volta o contorno a preto; o pagamento, esse sim, e'
    -- uma unica vez — ver zone_paid em award_zones)
    local zlive = {}
    for zi=1, zone_count do
        zlive[zi] = zone_complete(zi)
    end

    for x=1, board_size do
        for y=1, board_size do
            local zi = zone_grid[x][y]
            local px = mini_x + (x-1)*mini_gap
            local py = mini_y + (y-1)*mini_gap
            local col = zlive[zi] and 7 or 0

            if x == 1 or zone_grid[x-1][y] ~= zi then line(px, py, px, py+4, col) end
            if x == board_size or zone_grid[x+1][y] ~= zi then line(px+4, py, px+4, py+4, col) end
            if y == 1 or zone_grid[x][y-1] ~= zi then line(px, py, px+4, py, col) end
            if y == board_size or zone_grid[x][y+1] ~= zi then line(px, py+4, px+4, py+4, col) end
        end
    end

    -- desenha o tabuleiro principal (sem contorno)
    for x=1, board_size do
        for y=1, board_size do
            local px = main_x + (x-1)*main_gap
            local py = main_y + (y-1)*main_gap
            
            spr(5, px, py) 
            
            local stack = board[x][y]
            if #stack > 0 then
                -- sombra preta para dar profundidade
                if #stack > 1 then
                    pal(1, 0) pal(2, 0) pal(3, 0) pal(4, 0) 
                    spr(stack[#stack], px, py+1) 
                    pal()
                end
                
                -- desenha a peれせa normal no tabuleiro
                spr(stack[#stack], px, py)
            
                -- indicadores visuais de altura
                if #stack == 2 then spr(21, px, py)
                elseif #stack == 3 then spr(22, px, py) end
            end
        end
    end
    
    -- desenha cursor ou lixeira
    if not game_won and not game_lost then
        local cur_px = main_x + (cx-1)*main_gap
        local cur_py = main_y + (cy-1)*main_gap
        
        if trash_mode then
            spr(6, cur_px, cur_py)
            print("trash", cur_px-4, cur_py-8, 11)
        elseif #hand > 0 then
            local valid = can_place(cx, cy)
            local p = hand[selected_idx]
            
            -- pisca vermelho se houver um erro
            if error_timer > 0 and error_timer % 4 > 1 then
                pal(1,8) pal(2,8) pal(3,8) pal(4,8) pal(5,8) pal(6,8)
            end
            
            for i=1, #p.shape do
                local nx = cx + p.shape[i][1]
                local ny = cy + p.shape[i][2]
                
                if nx >= 1 and nx <= board_size and ny >= 1 and ny <= board_size then
                    local draw_x = main_x + (nx-1)*main_gap
                    local draw_y = main_y + (ny-1)*main_gap
                    
                    -- desenha a peれせa que se move normal (sem contorno)
                    spr(p.tiles[i], draw_x, draw_y) 
                    
                    if not valid then
                        line(draw_x, draw_y, draw_x+7, draw_y+7, 12) 
                        line(draw_x+7, draw_y, draw_x, draw_y+7, 12)
                    end
                end
            end
            pal() -- reseta a paleta sempre
        end
    end
    
    -- desenha as particulas
    for p in all(particles) do
        pset(p.x, p.y, p.c)
    end
    
    -- desenha a mao com contorno
    local foot_y = ui.hand.y
    local h_space = ui.hand.gap
    local start_x = ui.hand.x
    
    for h=1, #hand do
        local p = hand[h]
        local base_x = start_x + (h-1)*h_space
        local is_sel = (h == selected_idx)
        
        local bsize = is_sel and 5 or 3
        local bgap  = is_sel and 5 or 3
        
        local min_x, min_y = 99, 99
        for i=1, #p.shape do
            min_x = min(min_x, p.shape[i][1])
            min_y = min(min_y, p.shape[i][2])
        end
        
        for i=1, #p.shape do
            local dx = p.shape[i][1] - min_x
            local dy = p.shape[i][2] - min_y
            local spr_id = 16 + p.tiles[i]
            local sx_h = (spr_id % 16) * 8
            local sy_h = flr(spr_id / 16) * 8
            local draw_x = base_x + (dx * bgap)
            local draw_y = foot_y + (dy * bgap)
            
            -- usa a nova funれせれこo sspr_outlined para a mれこo
            sspr_outlined(sx_h, sy_h, 8, 8, draw_x, draw_y, bsize, bsize, 0)
        end
        
        if is_sel and not game_won and not game_lost and not trash_mode then
            line(base_x-2, foot_y + 24, base_x+10, foot_y + 24, 4)
        end
    end

    camera(0, 0)

    -- indica que o autoplay esta jogando e com qual perfil
    if autoplay then
        print("autoplay: "..ap_profile, 2, 122, 7)
    end

    -- telas de vitoria/derrota
    if game_won then
        rectfill(20, 45, 108, 75, 0)
        rect(21, 46, 107, 74, 7)
        print("aeee!", 44, 52, 10)
        print("mandou bem", 38, 62, 7)
    elseif game_lost then
        rectfill(20, 45, 108, 75, 0)
        rect(21, 46, 107, 74, 7)
        print("game over!", 44, 52, 8)
        print("se fudeu", 44, 62, 7)
    end
end


-- ==========================================
-- acoes e regras matematicas
-- ==========================================
function can_place(cx, cy)
    if #hand == 0 or trash_mode then return false end
    local p = hand[selected_idx]
    for i=1, #p.shape do
        local nx = cx + p.shape[i][1]
        local ny = cy + p.shape[i][2]
        if nx < 1 or nx > board_size or ny < 1 or ny > board_size then return false end
        if #board[nx][ny] >= max_stack then return false end
    end
    return true
end

function place_piece(cx, cy)
    local p = hand[selected_idx]

    -- coloca efetivamente a peca no board
    -- (e ja avalia se a peca foi perfeita: todos os tiles batendo
    -- com o modelo nas celulas onde cairam)
    local perfect = true
    for i=1, #p.shape do
        local nx = cx + p.shape[i][1]
        local ny = cy + p.shape[i][2]
        add(board[nx][ny], p.tiles[i])
        if p.tiles[i] ~= zone_to_tile[zones[nx][ny]] then
            perfect = false
        end
    end

    deli(hand, selected_idx)
    if selected_idx > #hand then selected_idx = max(1, #hand) end

    fill_hand()

    shake_amount = 0.5 -- um mini tremor gratificante ao encaixar a peca
    check_win_condition()

    -- peca perfeita arma o bonus para a PROXIMA pontuacao
    -- (depois do premio desta jogada; armar de novo nao acumula)
    if perfect and not game_won and not game_lost then
        if not combo_perfect_armed then
            combo_msg = "perfect!"
            combo_msg_timer = 45
        end
        combo_perfect_armed = true
    end

    check_game_over()
    sfx(1)
end

function rotate_piece()
    if #hand == 0 or trash_mode then return end
    local p = hand[selected_idx]
    p.shape = rotate_shape(p.shape)
    sfx(0)
end

-- ==========================================
-- funcoes auxiliares / melhorias
-- ==========================================

function spawn_particles(px, py)
    -- cria particulas coloridas saltando
    for i=1, 8 do
        add(particles, {
            x = px + 4,
            y = py + 4,
            vx = rnd(2)-1,
            vy = rnd(2)-1.5,
            c = flr(rnd(4))+8, -- cores brilhantes
            life = 15 + flr(rnd(10))
        })
    end
end

function fill_hand()
    while #hand < 5 and deck_count > 0 do
        local s_idx = flr(rnd(#shapes)) + 1
        local new_piece = { shape = {}, tiles = {} }
        for i=1, #shapes[s_idx] do
            add(new_piece.shape, {shapes[s_idx][i][1], shapes[s_idx][i][2]})
            add(new_piece.tiles, flr(rnd(4)) + 1)
        end
        add(hand, new_piece)
        deck_count -= 1
    end
end

function buy_piece_deck()
    -- menuitem pode chamar isto fora do jogo: ignora nesses casos
    if game_state ~= state_game or game_won or game_lost then return end

    if score >= 1 and deck_count < deck_max then
        score -= 1
        deck_count += 1
        fill_hand()
        sfx(4)
        zones_prev_move = 0 -- comprar e' uma jogada sem zona: quebra a corrente
        check_game_over()
    else
        -- sem ponto ou deck no teto
        error_timer = 10
        sfx(2)
    end
end

-- rotaciona uma shape 90 graus sem mexer em estado global
-- (mesma matematica de rotate_piece, mas devolve uma copia)
function rotate_shape(shape)
    local ns = {}
    local min_x, min_y = 99, 99
    for i=1, #shape do
        local nx = -shape[i][2]
        local ny = shape[i][1]
        add(ns, {nx, ny})
        if nx < min_x then min_x = nx end
        if ny < min_y then min_y = ny end
    end
    for i=1, #ns do
        ns[i][1] -= min_x
        ns[i][2] -= min_y
    end
    return ns
end

-- existe alguma ancora do tabuleiro onde esta shape encaixa?
-- (shapes normalizadas tem offsets >= 0, entao basta checar o limite superior)
function shape_fits_somewhere(shape)
    for x=1, board_size do
        for y=1, board_size do
            local ok = true
            for i=1, #shape do
                local nx = x + shape[i][1]
                local ny = y + shape[i][2]
                if nx > board_size or ny > board_size or #board[nx][ny] >= max_stack then
                    ok = false
                    break
                end
            end
            if ok then return true end
        end
    end
    return false
end

-- alguma peca da mao encaixa em algum lugar, em alguma rotacao?
function any_piece_fits()
    for h=1, #hand do
        local s = hand[h].shape
        for r=1, 4 do
            if shape_fits_somewhere(s) then return true end
            s = rotate_shape(s)
        end
    end
    return false
end

-- vitoria unica: replicar 100% o modelo
-- (toda celula com pilha e topo igual ao tile exigido pela zona)
-- chamada apos colocar peca E apos a lixeira — por isso o premio das
-- zonas e' pago aqui: qualquer acao que possa completar uma zona passa
-- por esta funcao antes do teste de vitoria
function check_win_condition()
    if game_won or game_lost then return end
    -- premia e registra as zonas desta jogada para a corrente
    zones_prev_move = award_zones()
    for x=1, board_size do
        for y=1, board_size do
            local stack = board[x][y]
            if #stack == 0 or stack[#stack] ~= zone_to_tile[zones[x][y]] then
                return
            end
        end
    end
    game_won = true
    music(-1) -- para a mれむsica de fundo
    sfx(5) -- toca fanfarra de vitれはria
end

-- derrota (sem resgate):
--   (a) travou: nenhuma peca da mao encaixa no tabuleiro
--   (b) deck zerou: o deck nunca pode chegar a 0
function check_game_over()
    if game_won or game_lost then return end
    if deck_count <= 0 or not any_piece_fits() then
        game_lost = true
        music(-1) -- para a mれむsica de fundo
        sfx(6) -- toca tristeza do game over
    end
end

-- ==========================================
-- autoplay (modo demo)
-- reproduz os perfis de bot do simulador (sim/driver.lua):
--   random = encaixe legal aleatorio
--   greedy = maximiza celulas corretas do modelo
--   smart  = greedy + gestao do deck + lixeira corretiva
-- um perfil e' sorteado a cada partida. ligar/desligar no
-- menu de pausa (enter -> "autoplay").
-- ==========================================
ap_profiles = {"random","greedy","smart"}

function ap_toggle()
    autoplay = not autoplay
    ap_plan = nil
    trash_mode = false
    if autoplay and game_state == state_game and not game_won and not game_lost then
        ap_new_match()
    end
end

function ap_new_match()
    ap_profile = ap_profiles[flr(rnd(#ap_profiles))+1]
    ap_plan = nil
    ap_wait = 20
    ap_ended = false
end

function ap_copy_shape(s)
    local c = {}
    for i=1,#s do add(c, {s[i][1], s[i][2]}) end
    return c
end

function ap_fits(shape, ax, ay)
    for i=1,#shape do
        local nx = ax + shape[i][1]
        local ny = ay + shape[i][2]
        if nx > board_size or ny > board_size or #board[nx][ny] >= max_stack then
            return false
        end
    end
    return true
end

-- todas as jogadas de encaixe legais (peca x rotacao x ancora)
function ap_moves()
    local mv = {}
    for h=1,#hand do
        local s = hand[h].shape
        for r=0,3 do
            if r > 0 then s = rotate_shape(s) end
            for x=1,board_size do
                for y=1,board_size do
                    if ap_fits(s, x, y) then
                        add(mv, {h=h, shape=s, x=x, y=y})
                    end
                end
            end
        end
    end
    return mv
end

-- ganho liquido de celulas corretas do modelo se a jogada for feita
function ap_gain(m)
    local tiles = hand[m.h].tiles
    local g = 0
    for i=1,#m.shape do
        local nx = m.x + m.shape[i][1]
        local ny = m.y + m.shape[i][2]
        local st = board[nx][ny]
        local alvo = zone_to_tile[zones[nx][ny]]
        local tinha = #st > 0 and st[#st] == alvo
        local tera = tiles[i] == alvo
        if tera and not tinha then g += 1 end
        if tinha and not tera then g -= 1 end
    end
    return g
end

function ap_can_buy()
    return score >= 1 and deck_count < deck_max
end

-- topo errado mais alto do tabuleiro (alvo da lixeira corretiva)
function ap_worst_cell()
    local best, bh = nil, 0
    for x=1,board_size do
        for y=1,board_size do
            local st = board[x][y]
            if #st > bh and st[#st] ~= zone_to_tile[zones[x][y]] then
                best = {x=x, y=y}
                bh = #st
            end
        end
    end
    return best
end

-- decide a proxima acao segundo o perfil (mesma logica do simulador)
function ap_decide()
    local mv = ap_moves()

    if ap_profile == "random" then
        if #mv > 0 then return {t="place", m=mv[flr(rnd(#mv))+1]} end
        if ap_can_buy() then return {t="buy"} end
        return nil
    end

    -- smart compra cedo para o deck nunca zerar
    if ap_profile == "smart" and deck_count <= 2 and ap_can_buy() then
        return {t="buy"}
    end

    if #mv > 0 then
        local best, bg = {}, -99
        for i=1,#mv do
            local g = ap_gain(mv[i])
            if g > bg then
                bg = g
                best = {mv[i]}
            elseif g == bg then
                add(best, mv[i])
            end
        end
        -- smart: se nada melhora o modelo, apaga um topo errado
        if ap_profile == "smart" and bg <= 0 and score >= 2 then
            local c = ap_worst_cell()
            if c then return {t="trash", x=c.x, y=c.y} end
        end
        return {t="place", m=best[flr(rnd(#best))+1]}
    end

    if ap_can_buy() then return {t="buy"} end
    return nil
end

-- executa o plano com cursor animado (uma celula por passo)
function ap_update()
    if ap_wait > 0 then
        ap_wait -= 1
        return
    end

    if ap_plan == nil then
        local a = ap_decide()
        if a == nil then
            -- sem acao (nao deveria ocorrer no v1.4: game over ja teria disparado)
            ap_wait = 30
            return
        end
        ap_plan = a
        if a.t == "place" then
            trash_mode = false
            selected_idx = a.m.h
            hand[a.m.h].shape = ap_copy_shape(a.m.shape)
        elseif a.t == "trash" then
            trash_mode = true
        end
        ap_wait = 8
        return
    end

    local a = ap_plan

    if a.t == "buy" then
        buy_piece_deck()
        ap_plan = nil
        ap_wait = 24
        return
    end

    local tx = a.t == "place" and a.m.x or a.x
    local ty = a.t == "place" and a.m.y or a.y

    if cx < tx then cx += 1
    elseif cx > tx then cx -= 1
    elseif cy < ty then cy += 1
    elseif cy > ty then cy -= 1
    else
        -- chegou no alvo: executa a acao
        if a.t == "place" then
            place_piece(tx, ty)
        else
            local stack = board[tx][ty]
            if #stack > 0 and score >= 1 then
                -- mesmo efeito da lixeira manual de update_game
                score -= 1
                deli(stack, #stack)
                shake_amount = 3
                sfx(3)
                spawn_particles(ui.board.x + (tx-1)*ui.board.gap, ui.board.y + (ty-1)*ui.board.gap)
                check_win_condition()
                check_game_over()
            end
            trash_mode = false
        end
        ap_plan = nil
        ap_wait = 20
        return
    end
    ap_wait = 3 -- velocidade do cursor
end

-- mantive esta funれせれこo caso vocれち queira usれく-la em sprites normais futuramente
function spr_outlined(id, x, y, out_col)
    out_col = out_col or 0 

    for i=1,15 do
        pal(i, out_col)
    end

    spr(id, x-1, y)
    spr(id, x+1, y)
    spr(id, x, y-1)
    spr(id, x, y+1)

    pal()
    spr(id, x, y)
end

-- nova funれ♥れ⬇️o: contorno para sprites redimensionados (como na hand e no model)
function sspr_outlined(sx, sy, sw, sh, dx, dy, dw, dh, out_col)
    out_col = out_col or 0 

    -- transforma as cores em preto
    for i=1,15 do
        pal(i, out_col)
    end

    -- desenha a silhueta em volta
    sspr(sx, sy, sw, sh, dx-1, dy, dw, dh)
    sspr(sx, sy, sw, sh, dx+1, dy, dw, dh)
    sspr(sx, sy, sw, sh, dx, dy-1, dw, dh)
    sspr(sx, sy, sw, sh, dx, dy+1, dw, dh)

    -- reseta paleta e desenha a cor normal no centro
    pal()
    sspr(sx, sy, sw, sh, dx, dy, dw, dh)
end