from rest_framework.pagination import PageNumberPagination
from rest_framework.response import Response


class PaginationStandard(PageNumberPagination):
    page_size = 50
    page_size_query_param = "taille"
    max_page_size = 200

    def get_paginated_response(self, data):
        return Response(
            {"total": self.page.paginator.count, "suivant": self.get_next_link(), "resultats": data}
        )

    def get_paginated_response_schema(self, schema):
        return {
            "type": "object",
            "required": ["total", "resultats"],
            "properties": {
                "total": {"type": "integer"},
                "suivant": {"type": "string", "nullable": True, "format": "uri"},
                "resultats": schema,
            },
        }
