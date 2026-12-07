package dev.br1ansouza.farol;

import android.os.Bundle;
import androidx.activity.EdgeToEdge;
import com.getcapacitor.BridgeActivity;
import dev.br1ansouza.farol.acesso.FarolAcessoPlugin;
import dev.br1ansouza.farol.localizacao.FarolLocalizacaoPlugin;

public class MainActivity extends BridgeActivity {

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        registerPlugin(FarolAcessoPlugin.class);
        registerPlugin(FarolLocalizacaoPlugin.class);
        super.onCreate(savedInstanceState);
        EdgeToEdge.enable(this);
    }
}
