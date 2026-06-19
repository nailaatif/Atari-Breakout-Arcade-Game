[ORG 0x0100]
jmp start



; Game State
score: dw 0
lives: db 3
ballX: db 40
ballY: db 18
ballDX: db 1        ; -1, 0, or 1 (for 45° and 90° angles)
ballDY: db -1       ; -1 or 1
paddleX: db 36
brickState: times 80 db 1
gameRunning: db 0
oldKbISR: dw 0, 0

; Brick color values 
brickScores: db 40, 30, 20, 10  ; Row 0=40, Row 1=30, Row 2=20, Row 3=10


; Messages
welcomeMsg: db '======== BREAKOUT GAME ========', 0
rulesMsg1: db 'Use LEFT and RIGHT arrow keys to move paddle', 0
rulesMsg2: db 'Break all bricks to win!', 0
rulesMsg3: db 'Red bricks = 40 points', 0
rulesMsg4: db 'Orange = 30, Yellow = 20, Green = 10', 0
rulesMsg5: db 'You have 3 lives - Lose life if ball falls', 0
rulesMsg6: db 'Ball angles: 45° and 90°', 0
rulesMsg7: db 'Press ENTER to start', 0
rulesMsg8: db 'Press ESC to exit', 0
scoreMsg: db 'Score: ', 0
livesMsg: db 'Lives: ', 0
gameOverMsg: db 'GAME OVER!', 0
winMsg: db 'YOU WIN! CONGRATULATIONS!', 0
finalScoreMsg: db 'Final Score: ', 0
pressKeyMsg: db 'Press any key to continue...', 0

excellentScoreMsg: db 'Excellent Performance!', 0
goodScoreMsg: db 'Good Job!', 0  
averageScoreMsg: db 'Nice Try!', 0
lowScoreMsg: db 'Better Luck Next Time!', 0

; MAIN PROGRAM
start:

    mov ax, 0x0003
    int 0x10
    
    ; Hide cursor
    mov ah, 0x01
    mov cx, 0x2000
    int 0x10
    
    call showWelcomeScreen
    
waitForStart:
    mov ah, 0x00
    int 0x16
    
    cmp al, 27      ; ESC
    je exitGame
    
    cmp al, 13      ; ENTER
    je startGame
    
    jmp waitForStart

startGame:
    call initGame
    call installKeyboardISR
    
gameLoop:
    cmp byte [gameRunning], 0
    je endGame
    
    call moveBall
    call checkCollisions
    call redrawScreen
    call checkWinCondition
    call delay
    
    jmp gameLoop

endGame:
    call restoreKeyboardISR
    call showGameOverScreen
    
    ; Wait for any key
    mov ah, 0x00
    int 0x16
    
    jmp exitGame

exitGame:
    ; Show cursor
    mov ah, 0x01
    mov cx, 0x0607
    int 0x10
    
    ; Clear screen
    mov ax, 0x0003
    int 0x10
    
    ; Exit to DOS
    mov ax, 0x4C00
    int 0x21
; INITIALIZE GAME

initGame:
    push ax
    push cx
    push di
    push es
    
    ; Reset game variables
    mov word [score], 0
    mov byte [lives], 3
    mov byte [gameRunning], 1
    mov byte [ballX], 40
    mov byte [ballY], 18
    mov byte [ballDX], 1
    mov byte [ballDY], -1
    mov byte [paddleX], 36
    
    ; Initialize all 80 bricks (4 rows x 20 bricks)
    mov ax, ds
    mov es, ax
    mov di, brickState
    mov al, 1
    mov cx, 80
    cld
    rep stosb
    
    ; Clear screen
    mov ax, 0x0003
    int 0x10
    
    ; Hide cursor
    mov ah, 0x01
    mov cx, 0x2000
    int 0x10
    
    pop es
    pop di
    pop cx
    pop ax
    ret
; KEYBOARD ISR - Real-time paddle control

installKeyboardISR:
    push ax
    push bx
    push dx
    push es
    
    mov ax, 0x3509
    int 0x21
    mov [oldKbISR], bx
    mov [oldKbISR+2], es
   
    push ds
    mov ax, cs
    mov ds, ax
    mov dx, keyboardISR
    mov ax, 0x2509
    int 0x21
    pop ds
    
    pop es
    pop dx
    pop bx
    pop ax
    ret

restoreKeyboardISR:
    push ax
    push dx
    push ds
    
    lds dx, [cs:oldKbISR]  ; Load segment:offset of old ISR
    mov ax, 0x2509
    int 0x21
    
    pop ds
    pop dx
    pop ax
    ret

keyboardISR:
    push ax
    push bx
    push ds
    
    mov ax, cs
    mov ds, ax
    
    in al, 0x60     ; Read scan code
    
    cmp al, 0x4B    ; Left arrow
    je moveLeft
    
    cmp al, 0x4D    ; Right arrow
    je moveRight
    
    jmp kbdDone

moveLeft:
    mov bl, [paddleX]
    cmp bl, 2
    jle kbdDone
    sub bl, 2       ; Faster movement
    mov [paddleX], bl
    jmp kbdDone

moveRight:
    mov bl, [paddleX]
    cmp bl, 70      ; 80 - 8 (paddle width) - 2
    jge kbdDone
    add bl, 2       ; Faster movement
    mov [paddleX], bl

kbdDone:
    mov al, 0x20    ; Send EOI to PIC
    out 0x20, al
    
    pop ds
    pop bx
    pop ax
    iret
; MOVE BALL - Physics simulation (45° and 90° angles only)
moveBall:
    push ax
    push bx
    
    ; Move X (DX can be -1, 0, or 1)
    mov al, [ballX]
    mov bl, [ballDX]
    cmp bl, 0
    je moveBallY
    jl moveBallXNeg
    
    inc al
    jmp moveBallXDone
    
moveBallXNeg:
    dec al
    
moveBallXDone:
    mov [ballX], al
    
moveBallY:
    ; Move Y (DY is always -1 or 1)
    mov al, [ballY]
    mov bl, [ballDY]
    cmp bl, 0
    jl moveBallYNeg
    
    inc al
    jmp moveBallYDone
    
moveBallYNeg:
    dec al
    
moveBallYDone:
    mov [ballY], al
    
    pop bx
    pop ax
    ret

; CHECK COLLISIONS - Ball vs walls, paddle, bricks
checkCollisions:
    push ax
    push bx
    push cx
    push dx
    push si
    
    ; Check LEFT WALL
    mov al, [ballX]
    cmp al, 0
    jle hitLeftWall
    jmp checkRightWall

hitLeftWall:
    mov byte [ballX], 1
    mov al, [ballDX]
    neg al
    mov [ballDX], al
    call makeBounceSound
    jmp checkTopWall

checkRightWall:
    ; Check RIGHT WALL
    mov al, [ballX]
    cmp al, 79
    jge hitRightWall
    jmp checkTopWall

hitRightWall:
    mov byte [ballX], 78
    mov al, [ballDX]
    neg al
    mov [ballDX], al
    call makeBounceSound

checkTopWall:
    ; Check TOP WALL
    mov al, [ballY]
    cmp al, 0
    jle hitTopWall
    jmp checkPaddle

hitTopWall:
    mov byte [ballY], 1
    mov byte [ballDY], 1
    call makeBounceSound
    jmp checkBricks

checkPaddle:
    ; Check PADDLE collision
    mov al, [ballY]
    cmp al, 20
    jne checkBricks
    
    mov al, [ballX]
    mov bl, [paddleX]
    cmp al, bl
    jl checkBricks
    
    add bl, 8       ; Paddle width
    cmp al, bl
    jge checkBricks
    
    ; Hit paddle!
    mov byte [ballDY], -1
    call makePaddleSound
    
    ; Change angle based on where ball hits paddle
    mov al, [ballX]
    mov bl, [paddleX]
    sub al, bl      ; Position relative to paddle start
    
    cmp al, 2
    jl setPaddleAngleLeft
    cmp al, 6
    jg setPaddleAngleRight
    
    ; Middle of paddle - straight up
    mov byte [ballDX], 0
    jmp checkBricks

setPaddleAngleLeft:
    mov byte [ballDX], -1
    jmp checkBricks

setPaddleAngleRight:
    mov byte [ballDX], 1

checkBricks:
    ; Check BRICK collision
    mov al, [ballY]
    cmp al, 2
    jl checkBottom
    cmp al, 5
    jg checkBottom
    
    ; Calculate brick index: (ballY - 2) * 20 + ballX / 4
    sub al, 2
    mov ah, 0
    mov bl, 20
    mul bl
    
    mov bl, [ballX]
    mov bh, 0
    shr bx, 2       ; Divide by 4 (each brick is 4 chars wide)
    add ax, bx
    
    cmp ax, 80
    jge checkBottom
    
    ; Check if brick exists
    mov si, ax
    mov bl, [brickState+si]
    cmp bl, 0
    je checkBottom
    
    ; BRICK HIT! Destroy it
    mov byte [brickState+si], 0
    
    ; Bounce ball - reverse Y direction
    mov al, [ballDY]
    neg al
    mov [ballDY], al
    
    ; Add score based on brick row
    mov al, [ballY]
    sub al, 2           ; Row index (0-3)
    mov bl, al
    mov bh, 0
    mov al, [brickScores+bx]
    mov ah, 0
    add [score], ax
    
    call makeBrickSound
    jmp collisionDone

checkBottom:
    ; Check if ball fell below paddle (LOSE LIFE)
    mov al, [ballY]
    cmp al, 22
    jl collisionDone
    
    ; Lost life!
    mov al, [lives]
    dec al
    mov [lives], al
    call makeLoseLifeSound
    
    cmp al, 0
    je gameOverCollision
    
    ; Reset ball position
    mov byte [ballX], 40
    mov byte [ballY], 18
    mov byte [ballDX], 1
    mov byte [ballDY], -1
    
    ; Pause briefly
    mov cx, 3
resetDelay:
    call delay
    loop resetDelay
    
    jmp collisionDone

gameOverCollision:
    mov byte [gameRunning], 0

collisionDone:
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
; CHECK WIN CONDITION - All bricks destroyed?
checkWinCondition:
    push ax
    push cx
    push si
    
    ; Scan brick array for any remaining bricks
    mov si, brickState
    mov cx, 80
checkBrickLoop:
    mov al, [si]
    cmp al, 1
    je brickFound
    inc si
    loop checkBrickLoop
    
    ; No bricks found - WIN!
    mov byte [gameRunning], 0
    jmp winDone

brickFound:
winDone:
    pop si
    pop cx
    pop ax
    ret
; REDRAW SCREEN - Full screen refresh
redrawScreen:
    push ax
    push bx
    push cx
    push dx
    push si
    
    ; Clear screen using scroll
    mov ax, 0x0600
    mov bh, 0x07
    mov cx, 0x0000
    mov dx, 0x184F
    int 0x10
    
    ; Draw top border with color
    mov dh, 0
    mov dl, 0
    mov ah, 0x02
    mov bh, 0
    int 0x10
    
    mov cx, 80
    mov bl, 0x1E        ; Yellow on blue
drawTopBorder:
    push cx
    mov ah, 0x09
    mov al, 205         ; Double line character
    mov cx, 1
    int 0x10
    
    mov ah, 0x03
    int 0x10
    inc dl
    mov ah, 0x02
    int 0x10
    
    pop cx
    loop drawTopBorder
    
    ; Draw 4 rows of bricks (20 bricks each)
    mov si, 0
    mov cx, 4
    mov dh, 2

drawBricksRow:
    push cx
    mov cx, 20
    mov dl, 0

drawBricksCol:
    push cx
    push dx
    
    ; Check if brick exists
    mov al, [brickState+si]
    cmp al, 0
    je skipBrick
    
    ; Set cursor position
    mov ah, 0x02
    mov bh, 0
    int 0x10
    
    ; Set color based on row
    mov bl, 0x44        ; Red background
    cmp dh, 2
    je drawBrick
    mov bl, 0x01        ; Brown/Orange background
    cmp dh, 3
    je drawBrick
    mov bl, 0x4E        ; Yellow background
    cmp dh, 4
    je drawBrick
    mov bl, 0x22        ; Green background

drawBrick:
    ; Draw brick (3 chars wide)
    mov ah, 0x09
    mov al, 219         ; Solid block
    mov cx, 3
    int 0x10

skipBrick:
    inc si
    pop dx
    add dl, 4           ; Move to next brick position
    pop cx
    loop drawBricksCol
    
    inc dh
    pop cx
    loop drawBricksRow
    
    ; Draw paddle
    mov dh, 20
    mov dl, [paddleX]
    mov ah, 0x02
    mov bh, 0
    int 0x10
    
    mov cx, 8
drawPaddleLoop:
    push cx
    mov ah, 0x09
    mov al, 219
    mov bl, 0x19        ; Bright blue
    mov cx, 1
    int 0x10
    
    ; Move cursor right
    mov ah, 0x03
    int 0x10
    inc dl
    mov ah, 0x02
    int 0x10
    
    pop cx
    loop drawPaddleLoop
    
    ; Draw ball
    mov dh, [ballY]
    mov dl, [ballX]
    mov ah, 0x02
    mov bh, 0
    int 0x10
    
    mov ah, 0x09
    mov al, 'O'
    mov bl, 0x0F        ; Bright white
    mov cx, 1
    int 0x10
    
    ; Draw game status with colors
    mov dh, 22
    mov dl, 2
    mov ah, 0x02
    mov bh, 0
    int 0x10
    
    mov si, scoreMsg
    call printString
    
    mov ax, [score]
    call printNumber
    
    mov dh, 22
    mov dl, 40
    mov ah, 0x02
    mov bh, 0
    int 0x10
    
    mov si, livesMsg
    call printString
    
    mov al, [lives]
    mov ah, 0
    call printNumber
    
    ; Draw bottom border
    mov dh, 24
    mov dl, 0
    mov ah, 0x02
    mov bh, 0
    int 0x10
    
    mov cx, 80
    mov bl, 0x1E        ; Yellow on blue
drawBottomBorder:
    push cx
    mov ah, 0x09
    mov al, 205
    mov cx, 1
    int 0x10
    
    mov ah, 0x03
    int 0x10
    inc dl
    mov ah, 0x02
    int 0x10
    pop cx
    loop drawBottomBorder
    
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
; WELCOME SCREEN
showWelcomeScreen:
    push ax
    push bx
    push cx
    push dx
    push si
    
    ; Clear screen with clean background
    mov ax, 0x0600
    mov bh, 0x07        ; Light gray on black 
    mov cx, 0x0000
    mov dx, 0x184F
    int 0x10
    
    ; Draw top border
    mov dh, 1
    mov dl, 20
    mov ah, 0x02
    mov bh, 0
    int 0x10
    
    mov cx, 40
    mov bl, 0x07        ; Light gray
drawWelcomeBorder:
    push cx
    mov ah, 0x09
    mov al, 196         ; Single line character
    mov cx, 1
    int 0x10
    
    mov ah, 0x03
    int 0x10
    inc dl
    mov ah, 0x02
    int 0x10
    pop cx
    loop drawWelcomeBorder
    
    mov dh, 3
    mov dl, 25
    mov ah, 0x02
    int 0x10
    mov bl, 0x0F        ; Bright white 
    mov si, welcomeMsg
    call printStringColor
    
    mov dh, 6
    mov dl, 20
    mov ah, 0x02
    int 0x10
    mov bl, 0x07        ; Light gray
    mov si, rulesMsg1
    call printStringColor
    
    mov dh, 7
    mov dl, 28
    mov ah, 0x02
    int 0x10
    mov bl, 0x07
    mov si, rulesMsg2
    call printStringColor
    
    mov dh, 9
    mov dl, 25
    mov ah, 0x02
    int 0x10
    mov bl, 0x0C        ; Light red
    mov si, rulesMsg3
    call printStringColor
    
    mov dh, 10
    mov dl, 23
    mov ah, 0x02
    int 0x10
    mov bl, 0x06        ; Brown
    mov si, rulesMsg4
    call printStringColor
    
    mov dh, 11
    mov dl, 25
    mov ah, 0x02
    int 0x10
    mov bl, 0x0A        ; Light green
    mov si, rulesMsg5
    call printStringColor
    
    mov dh, 12
    mov dl, 26
    mov ah, 0x02
    int 0x10
    mov bl, 0x07        ; Light gray
    mov si, rulesMsg6
    call printStringColor
    
    mov dh, 15
    mov dl, 30
    mov ah, 0x02
    int 0x10
    mov bl, 0x0F        ; Bright white 
    mov si, rulesMsg7
    call printStringColor
    
    mov dh, 16
    mov dl, 31
    mov ah, 0x02
    int 0x10
    mov bl, 0x0C        ; Light red 
    mov si, rulesMsg8
    call printStringColor
    
    mov dh, 19
    mov dl, 20
    mov ah, 0x02
    mov bh, 0
    int 0x10
    
    mov cx, 40
    mov bl, 0x07        ; Light gray
drawBottomWelcomeBorder:
    push cx
    mov ah, 0x09
    mov al, 196         ; Single line character
    mov cx, 1
    int 0x10
    
    mov ah, 0x03
    int 0x10
    inc dl
    mov ah, 0x02
    int 0x10
    pop cx
    loop drawBottomWelcomeBorder
    
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
; GAME OVER SCREEN -
showGameOverScreen:
    push ax
    push bx
    push cx
    push dx
    push si
    
    mov ax, 0x0600
    mov bh, 0x07        ; Light gray on black 
    mov cx, 0x0000
    mov dx, 0x184F
    int 0x10
    
    ; Draw simple top border
    mov dh, 1
    mov dl, 20
    mov ah, 0x02
    mov bh, 0
    int 0x10
    
    mov cx, 40
    mov bl, 0x07        ; Light gray
drawGameOverBorderTop:
    push cx
    mov ah, 0x09
    mov al, 196         ; Single line character
    mov cx, 1
    int 0x10
    
    mov ah, 0x03
    int 0x10
    inc dl
    mov ah, 0x02
    int 0x10
    pop cx
    loop drawGameOverBorderTop
    
    ; Check if won or lost
    cmp byte [lives], 0
    je showLoseScreenPro
    
    mov dh, 4
    mov dl, 30
    mov ah, 0x02
    int 0x10
    mov bl, 0x0A        ; Light green (success color)
    mov si, winMsg
    call printStringColor
    jmp showFinalScorePro

showLoseScreenPro:
    mov dh, 4
    mov dl, 35
    mov ah, 0x02
    int 0x10
    mov bl, 0x0C        ; Light red 
    mov si, gameOverMsg
    call printStringColor

showFinalScorePro:
    mov dh, 8
    mov dl, 33
    mov ah, 0x02
    int 0x10
    mov bl, 0x0F        ; Bright white 
    mov si, finalScoreMsg
    call printStringColor
    
    ; Display score
    mov dh, 8
    mov dl, 46
    mov ah, 0x02
    int 0x10
    
    mov ax, [score]
    call printNumber
    
    mov dh, 11
    mov dl, 28
    mov ah, 0x02
    int 0x10
    
    mov ax, [score]
    cmp ax, 1000
    jge excellentScore
    cmp ax, 500
    jge goodScore
    cmp ax, 200
    jge averageScore
    
    ; Low score message
    mov bl, 0x07        ; Light gray
    mov si, lowScoreMsg
    jmp showPerformanceMsg

averageScore:
    mov bl, 0x07        ; Light gray
    mov si, averageScoreMsg
    jmp showPerformanceMsg

goodScore:
    mov bl, 0x0E        ; Yellow
    mov si, goodScoreMsg
    jmp showPerformanceMsg

excellentScore:
    mov bl, 0x0A        ; Light green
    mov si, excellentScoreMsg

showPerformanceMsg:
    call printStringColor
    
    mov dh, 14
    mov dl, 25
    mov ah, 0x02
    int 0x10
    mov bl, 0x07        ; Light gray
    mov si, pressKeyMsg
    call printStringColor
    
    mov dh, 17
    mov dl, 20
    mov ah, 0x02
    mov bh, 0
    int 0x10
    
    mov cx, 40
    mov bl, 0x07        ; Light gray
drawGameOverBorderBottom:
    push cx
    mov ah, 0x09
    mov al, 196         ; Single line character
    mov cx, 1
    int 0x10
    
    mov ah, 0x03
    int 0x10
    inc dl
    mov ah, 0x02
    int 0x10
    pop cx
    loop drawGameOverBorderBottom
    
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; UTILITY FUNCTIONS - 
printString:
    push ax
    push si
    push bx
    
    mov bx, 0x0007     
    cld
printLoop:
    lodsb
    cmp al, 0
    je printDone
    mov ah, 0x0E
    int 0x10
    jmp printLoop
    
printDone:
    pop bx
    pop si
    pop ax
    ret

printNumber:
    push ax
    push bx
    push cx
    push dx
    
    mov bx, 10
    mov cx, 0
    
    cmp ax, 0
    jne divLoop
    mov dl, '0'
    mov ah, 0x02
    int 0x21
    jmp printNumDone
    
divLoop:
    xor dx, dx
    div bx
    push dx
    inc cx
    test ax, ax
    jnz divLoop
    
printDigits:
    pop dx
    add dl, '0'
    mov ah, 0x02
    int 0x21
    loop printDigits
    
printNumDone:
    pop dx
    pop cx
    pop bx
    pop ax
    ret

printStringColor:
    push ax
    push si
    push cx
    push bx
    
    cld
printColorLoop:
    lodsb
    cmp al, 0
    je printColorDone
    
    mov ah, 0x09
    mov bh, 0
    mov cx, 1
    int 0x10
    
    ; Move cursor forward
    mov ah, 0x03
    int 0x10
    inc dl
    mov ah, 0x02
    int 0x10
    
    jmp printColorLoop
    
printColorDone:
    pop bx
    pop cx
    pop si
    pop ax
    ret
makeBounceSound:
    push ax
    push cx
    
    mov al, 0xB6
    out 0x43, al
    
    mov ax, 1200
    out 0x42, al
    mov al, ah
    out 0x42, al
    
    in al, 0x61
    or al, 0x03
    out 0x61, al
    
    mov cx, 0x2000
bounceDelay:
    loop bounceDelay
    
    in al, 0x61
    and al, 0xFC
    out 0x61, al
    
    pop cx
    pop ax
    ret

makePaddleSound:
    push ax
    push cx
    
    mov al, 0xB6
    out 0x43, al
    
    mov ax, 800
    out 0x42, al
    mov al, ah
    out 0x42, al
    
    in al, 0x61
    or al, 0x03
    out 0x61, al
    
    mov cx, 0x3000
paddleDelay:
    loop paddleDelay
    
    in al, 0x61
    and al, 0xFC
    out 0x61, al
    
    pop cx
    pop ax
    ret

makeBrickSound:
    push ax
    push cx
    
    mov al, 0xB6
    out 0x43, al
    
    mov ax, 2000
    out 0x42, al
    mov al, ah
    out 0x42, al
    
    in al, 0x61
    or al, 0x03
    out 0x61, al
    
    mov cx, 0x1000
brickDelay:
    loop brickDelay
    
    in al, 0x61
    and al, 0xFC
    out 0x61, al
    
    pop cx
    pop ax
    ret

makeLoseLifeSound:
    push cx
    push ax
    
    mov cx, 2
loseBeep:
    push cx
    
    mov al, 0xB6
    out 0x43, al
    
    mov ax, 400
    out 0x42, al
    mov al, ah
    out 0x42, al
    
    in al, 0x61
    or al, 0x03
    out 0x61, al
    
    mov cx, 0x5000
loseDelay1:
    loop loseDelay1
    
    in al, 0x61
    and al, 0xFC
    out 0x61, al
    
    mov cx, 0x3000
loseDelay2:
    loop loseDelay2
    
    pop cx
    loop loseBeep
    
    pop ax
    pop cx
    ret

delay:
    push cx
    push dx
    
    mov cx, 0x0001
    mov dx, 0x0000
delayLoop:
    sub dx, 1
    sbb cx, 0
    jnz delayLoop
    cmp dx, 0
    jne delayLoop
    
    pop dx
    pop cx
    ret