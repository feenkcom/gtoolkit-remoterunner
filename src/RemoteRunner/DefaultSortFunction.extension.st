Extension { #name : #DefaultSortFunction }

{ #category : #'*RemoteRunner' }
DefaultSortFunction class >> fromSton: stonReader [
	stonReader
		parseMapDo: [ :key :value | stonReader error: 'DefaultSortFunction must have an empty map' ].
	^ SortFunction default
]
