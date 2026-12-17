package dev.br1ansouza.farol;

import android.os.Build;
import android.os.Bundle;
import androidx.activity.EdgeToEdge;
import com.getcapacitor.BridgeActivity;
import dev.br1ansouza.farol.acesso.FarolAcessoPlugin;
import dev.br1ansouza.farol.atualizacao.FarolAtualizacaoPlugin;
import dev.br1ansouza.farol.localizacao.FarolLocalizacaoPlugin;
import dev.br1ansouza.farol.widget.FarolWidgetPlugin;

public class MainActivity extends BridgeActivity {

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        registerPlugin(FarolAcessoPlugin.class);
        registerPlugin(FarolAtualizacaoPlugin.class);
        registerPlugin(FarolLocalizacaoPlugin.class);
        registerPlugin(FarolWidgetPlugin.class);
        super.onCreate(savedInstanceState);
        EdgeToEdge.enable(this);
        // O bloqueio do app só vale depois que ele volta para a tela. Sem isto, a lista
        // de apps recentes continuaria mostrando o mapa com a posição de todo mundo.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(false);
        }
    }
}
