# V2.1 — correção de fechamento MPC

A V2 impunha 10 segundos reais entre comandos ao mesmo atuador. A 60x isso equivale a 10 minutos simulados. A V2.1 permite OFF de válvulas MPC sem esperar o cooldown de ON, limitando repetição de OFF a 2 segundos reais. Mantém o controle manual, demais atuadores e detectores. Não altera a plataforma Docker.

Validação necessária no Godot: comparar horário de abertura/fechamento e litros de um pulso de 5 minutos (alvo 6,67 L). A comunicação e amostragem ainda podem causar atraso. Não usar esta versão em experimentos definitivos antes do teste.
