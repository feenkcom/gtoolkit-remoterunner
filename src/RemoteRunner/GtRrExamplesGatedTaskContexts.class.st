Class {
	#name : #GtRrExamplesGatedTaskContexts,
	#superclass : #Collection,
	#instVars : [
		'items',
		'afterFirstBlock'
	],
	#category : #RemoteRunner
}

{ #category : #'instance creation' }
GtRrExamplesGatedTaskContexts class >> withAll: aCollection afterFirst: aBlock [
	"Answer the items of aCollection, evaluating aBlock once, the first time the first item has been enumerated"
	^self new setItems: aCollection afterFirst: aBlock
]

{ #category : #enumerating }
GtRrExamplesGatedTaskContexts >> collect: aBlock [
	^items collect: aBlock
]

{ #category : #enumerating }
GtRrExamplesGatedTaskContexts >> do: aBlock [
	items withIndexDo: 
			[:each :index |
			aBlock value: each.
			index = 1 ifTrue: [self evaluateAfterFirst]]
]

{ #category : #private }
GtRrExamplesGatedTaskContexts >> evaluateAfterFirst [
	"Evaluate the after first block only once, later enumerations (e.g. when the job is terminated) aren't gated"
	| block |
	block := afterFirstBlock.
	afterFirstBlock := [].
	block value
]

{ #category : #initialization }
GtRrExamplesGatedTaskContexts >> setItems: aCollection afterFirst: aBlock [
	items := aCollection asArray.
	afterFirstBlock := aBlock
]

{ #category : #accessing }
GtRrExamplesGatedTaskContexts >> size [
	^items size
]
