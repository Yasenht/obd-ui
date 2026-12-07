import 'package:drive_scope/models/vehicle_catalog_data.dart';

/// كتالوج صغير للاختبارات بنفس صيغة `assets/vehicle_catalog/catalog.json`.
/// بيانات توضيحية للاختبار فقط.
VehicleCatalogData fixtureCatalog() => VehicleCatalogData.fromJson({
      'version': 'fixture',
      'manufacturers': [
        {
          'id': 'toyota',
          'name': 'Toyota',
          'nameAr': 'تويوتا',
          'country': 'JP',
          'logo': 'toyota',
          'regions': ['ly', 'mena', 'global'],
          'aliases': ['Toyota Motor'],
          'rank': 1,
          'models': [
            {
              'id': 'toyota/corolla',
              'name': 'Corolla',
              'aliases': ['كورولا'],
              'body': ['sedan'],
              'years': [1966, null],
              'gens': [
                {
                  'id': 'toyota/corolla/e170',
                  'name': 'E170',
                  'years': [2014, 2019],
                  'trims': ['XLi', 'GLi'],
                  'engines': [
                    {
                      'id': 'toyota/corolla/e170/1_6-petrol-1zr-fe',
                      'l': 1.6,
                      'fuel': 'petrol',
                      'code': '1ZR-FE',
                      'cyl': 4,
                      'trans': ['MT', 'CVT'],
                      'drive': ['FWD'],
                    },
                  ],
                },
                {
                  'id': 'toyota/corolla/e210',
                  'name': 'E210',
                  'years': [2019, null],
                  'engines': [
                    {
                      'id': 'toyota/corolla/e210/1_6-petrol',
                      'l': 1.6,
                      'fuel': 'petrol',
                      'trans': ['CVT'],
                    },
                    {
                      'id': 'toyota/corolla/e210/1_8-hybrid-2zr-fxe',
                      'l': 1.8,
                      'fuel': 'hybrid',
                      'code': '2ZR-FXE',
                      'trans': ['CVT'],
                      'drive': ['FWD'],
                    },
                  ],
                },
              ],
            },
            {
              'id': 'toyota/land-cruiser',
              'name': 'Land Cruiser',
              'aliases': ['لاندكروزر', 'LC'],
              'body': ['suv'],
              'years': [1951, null],
              'engines': [
                {
                  'id': 'toyota/land-cruiser/4_0-petrol-1gr-fe',
                  'l': 4.0,
                  'fuel': 'petrol',
                  'code': '1GR-FE',
                  'trans': ['AT'],
                  'drive': ['4WD'],
                },
              ],
            },
          ],
        },
        {
          'id': 'volkswagen',
          'name': 'Volkswagen',
          'nameAr': 'فولكس فاجن',
          'country': 'DE',
          'logo': 'volkswagen',
          'regions': ['global', 'ly'],
          'aliases': ['VW', 'فولكس'],
          'rank': 7,
          'models': [
            {
              'id': 'volkswagen/golf',
              'name': 'Golf',
              'body': ['hatchback'],
              'years': [1974, null],
            },
          ],
        },
        {
          'id': 'bmw',
          'name': 'BMW',
          'nameAr': 'بي ام دبليو',
          'country': 'DE',
          'logo': 'bmw',
          'regions': ['global'],
          'rank': 15,
          'models': [
            {
              'id': 'bmw/3-series',
              'name': '3 Series',
              'aliases': ['Series 3'],
              'body': ['sedan'],
              'years': [1975, null],
            },
          ],
        },
        {
          'id': 'honda',
          'name': 'Honda',
          'nameAr': 'هوندا',
          'country': 'JP',
          'logo': 'honda',
          'regions': ['global', 'na'],
          'models': [
            {
              'id': 'honda/accord',
              'name': 'Accord',
              'body': ['sedan', 'coupe'],
              'years': [1976, null],
              'gens': [
                {
                  'id': 'honda/accord/7th',
                  'name': '7th gen',
                  'years': [2003, 2007],
                  'engines': [
                    {
                      'id': 'honda/accord/7th/2_4-petrol-k24a',
                      'l': 2.4,
                      'fuel': 'petrol',
                      'code': 'K24A',
                    },
                    {
                      'id': 'honda/accord/7th/3_0-petrol-j30a4',
                      'l': 3.0,
                      'fuel': 'petrol',
                      'code': 'J30A4',
                      'trans': ['AT', 'MT'],
                    },
                  ],
                },
              ],
            },
          ],
        },
        for (final id in ['chrysler', 'dodge', 'jeep'])
          {
            'id': id,
            'name':
                id == 'jeep' ? 'Jeep' : (id == 'dodge' ? 'Dodge' : 'Chrysler'),
            'nameAr': id,
            'country': 'US',
            'logo': id,
            'regions': ['na'],
            'models': [
              if (id == 'jeep')
                {
                  'id': 'jeep/wrangler',
                  'name': 'Wrangler',
                  'body': ['suv'],
                  'years': [1986, null],
                },
            ],
          },
        {
          'id': 'land-rover',
          'name': 'Land Rover',
          'nameAr': 'لاند روفر',
          'country': 'GB',
          'logo': 'land-rover',
          'regions': ['global'],
          'models': [
            {
              'id': 'land-rover/defender',
              'name': 'Defender',
              'body': ['suv'],
              'years': [1983, null],
            },
          ],
        },
        {
          'id': 'range-rover',
          'name': 'Range Rover',
          'nameAr': 'رنج روفر',
          'country': 'GB',
          'regions': ['global'],
          'parent': 'land-rover',
          'models': [
            {
              'id': 'range-rover/range-rover-sport',
              'name': 'Range Rover Sport',
              'aliases': ['Sport'],
              'body': ['suv'],
              'years': [2005, null],
            },
          ],
        },
        // سجل تالف يُتجاهل دون إسقاط الكتالوج.
        {'name': 'NoId'},
      ],
      'wmi': [
        {
          'code': 'JT',
          'makes': ['toyota']
        },
        {
          'code': 'WVW',
          'makes': ['volkswagen'],
          'country': 'DE'
        },
        {
          'code': '1HG',
          'makes': ['honda'],
          'country': 'US'
        },
        {
          'code': '1C4',
          'makes': ['chrysler', 'dodge', 'jeep'],
          'country': 'US'
        },
        {
          'code': 'SAL',
          'makes': ['land-rover', 'range-rover'],
          'country': 'GB'
        },
        {'code': 'BAD'},
      ],
    });
