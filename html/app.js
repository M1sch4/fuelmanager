console.log("fuelmanager NUI loaded");

window.addEventListener('message', function(event) {
    console.log("NUI message received", event.data);
    if (event.data && event.data.action === 'open') {
        showFuelUI(event.data);
    }
    if (event.data && event.data.action === 'close') {
        document.getElementById('fuel-ui').style.display = 'none';
    }
});

// Fallback-Test-Button für manuelles Öffnen
if (!window.__fuelTestButton) {
    window.__fuelTestButton = true;
    const btn = document.createElement('button');
    btn.textContent = 'TEST UI ÖFFNEN';
    btn.style.position = 'fixed';
    btn.style.top = '10px';
    btn.style.right = '10px';
    btn.style.zIndex = 9999;
    btn.onclick = function() {
        showFuelUI({fuelType:'benzin', fuel:50, maxFuel:100, pricePerLiter:2, missing:50});
    };
    document.body.appendChild(btn);
}

function showFuelUI(data) {
    console.log("showFuelUI called", data);
    const ui = document.getElementById('fuel-ui');
    const typesDiv = document.getElementById('fuel-types');
    const literInput = document.getElementById('liter');
    const priceLabel = document.getElementById('price-label');
    ui.style.display = 'block';

    // Kraftstofftypen mit Preisen
    const types = [
        { key: 'benzin', label: 'Benzin', icon: 'zapf_benzin.png', price: data.priceBenzin },
        { key: 'diesel', label: 'Diesel', icon: 'zapf_diesel.png', price: data.priceDiesel },
        { key: 'elektro', label: 'Elektro', icon: 'zapf_elektro.png', price: data.priceElektro }
    ];
    typesDiv.innerHTML = '';
    types.forEach(type => {
        const div = document.createElement('div');
        div.className = 'fuel-type';
        div.dataset.type = type.key;
        div.innerHTML = `<img src="${type.icon}" alt="${type.label}"><span>${type.label}</span><span class='fuel-price'>$${type.price}/L</span>`;
        // Auswahl-Logik:
        if (data.fuelType === 'elektro') {
            // Nur Elektro auswählbar
            if (type.key === 'elektro') div.classList.add('selected');
            if (type.key !== 'elektro') div.classList.add('disabled');
        } else {
            // Benzin- und Diesel-Fahrzeuge: beide auswählbar, Elektro ausgegraut
            if (type.key === data.fuelType) div.classList.add('selected');
            if (type.key === 'elektro') div.classList.add('disabled');
        }
        div.onclick = function() {
            if (!div.classList.contains('disabled')) {
                document.querySelectorAll('.fuel-type').forEach(e => e.classList.remove('selected'));
                div.classList.add('selected');
                updatePrice();
            }
        };
        typesDiv.appendChild(div);
    });

    // Liter-Eingabe
    literInput.value = Math.max(1, Math.floor(data.missing));
    literInput.max = Math.floor(data.missing);
    literInput.min = 1;
    literInput.oninput = updatePrice;

    function updatePrice() {
        const selected = document.querySelector('.fuel-type.selected');
        const liters = parseInt(literInput.value) || 1;
        let pricePerLiter = data.priceBenzin;
        if (selected) {
            if (selected.dataset.type === 'diesel') pricePerLiter = data.priceDiesel;
            if (selected.dataset.type === 'elektro') pricePerLiter = data.priceElektro;
        }
        const price = Math.floor(liters * pricePerLiter);
        priceLabel.textContent = `Preis: $${price}`;
    }
    updatePrice();

    // Button-Handling
    document.getElementById('fuel-submit').onclick = function() {
        const selected = document.querySelector('.fuel-type.selected');
        if (!selected) return;
        const fuelType = selected.dataset.type;
        const liters = parseInt(literInput.value) || 1;
        fetch(`https://${GetParentResourceName()}/fuelmanager_submit`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ fuelType, liters })
        }).then(() => {
            ui.style.display = 'none';
        });
    };
    document.getElementById('fuel-cancel').onclick = function() {
        fetch(`https://${GetParentResourceName()}/fuelmanager_cancel`, { method: 'POST' })
            .then(() => { ui.style.display = 'none'; });
    };
} 