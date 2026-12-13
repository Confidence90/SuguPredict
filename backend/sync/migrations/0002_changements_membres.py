"""Les membres créés avant le sprint 3 entrent dans le journal du pull (empreinte PIN des gérants)."""

from django.db import migrations


def noter_membres(apps, schema_editor):
    Membre = apps.get_model("boutiques", "Membre")
    Changement = apps.get_model("sync", "Changement")
    Changement.objects.bulk_create(
        [
            Changement(boutique_id=m.boutique_id, entite="membre", entite_id=m.pk)
            for m in Membre.objects.all()
        ]
    )


class Migration(migrations.Migration):
    dependencies = [
        ("sync", "0001_initial"),
        ("boutiques", "0002_initial"),
    ]

    operations = [migrations.RunPython(noter_membres, migrations.RunPython.noop)]
