from django.urls import path

from . import views

urlpatterns = [
    path("sync/push", views.PushVue.as_view(), name="sync-push"),
    path("sync/pull", views.PullVue.as_view(), name="sync-pull"),
    path("sync/rejets", views.RejetsVue.as_view(), name="sync-rejets"),
]
